import { assertEquals } from 'jsr:@std/assert@1';
import type { Answer } from '../_shared/auth.ts';
import { EmailGatewayError } from '../_shared/email/email_gateway.ts';
import { fakeGetClaims, now, nowSeconds, post, userClaims, userId } from '../_shared/auth_testing.ts';
import {
  createDeleteHandler,
  type DeleteDeps,
  deletionReasons,
  isRecentPasswordSignIn,
  reauthenticationSeconds,
} from './handler.ts';

const url = 'https://api.example.com/functions/v1/delete-account';
const ok: Answer<string> = { data: null, error: null };
const address = 'a@example.com';
const deleted: Answer<string> = { data: address, error: null };
const notSent = 'delete-account: confirmation mail not sent';

/** [answers.claims] replaces the token check's answer for every token. */
function setUp(
  answers: {
    claims?: Answer<never>;
    deletion?: Answer<string>;
    send?: DeleteDeps['sendConfirmation'];
    erase?: DeleteDeps['deleteAnalytics'];
    background?: DeleteDeps['background'];
  } = {},
) {
  const calls: string[] = [];
  const work: Promise<void>[] = [];
  const logs: string[] = [];
  const tokens = fakeGetClaims({
    fresh: userClaims(10),
    stale: userClaims(reauthenticationSeconds + 1),
    anon: { role: 'anon' },
  });
  const handler = createDeleteHandler({
    getClaims: answers.claims ? () => Promise.resolve(answers.claims!) : tokens,
    deleteAccount: (id, reason) => {
      calls.push(`${id} ${reason}`);
      return Promise.resolve(answers.deletion ?? ok);
    },
    sendConfirmation: answers.send !== undefined ? answers.send : (email) => {
      calls.push(`mail ${email}`);
      return Promise.resolve();
    },
    deleteAnalytics: answers.erase ?? null,
    background: answers.background ?? ((promise) => void work.push(promise)),
    now: () => now,
    log: (line) => logs.push(line),
  });
  return { handler, calls, logs, work };
}

Deno.test('a fresh password sign-in deletes the account, then answers', async () => {
  const { handler, calls } = setUp();

  const response = await handler(post(url, 'fresh', { reason: 'too_expensive' }));

  assertEquals(response.status, 200);
  assertEquals(await response.json(), { status: 'deleted' });
  assertEquals(calls, [`${userId} too_expensive`]);
});

Deno.test('the body is optional; the id never comes from it', async () => {
  const { handler, calls } = setUp();

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals((await handler(post(url, 'fresh', { user_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' }))).status, 200);
  assertEquals(calls, [`${userId} null`, `${userId} null`]);
});

Deno.test('a session whose password sign-in is older than five minutes must sign in again', async () => {
  const { handler, calls } = setUp();

  const response = await handler(post(url, 'stale'));

  assertEquals(response.status, 403);
  assertEquals(await response.json(), { error: 'reauthentication_required' });
  assertEquals(calls, []);
});

Deno.test('no token, an invalid one, or the anon key is a 401 and deletes nothing', async () => {
  const { handler, calls } = setUp();

  for (const token of [null, 'forged', 'anon']) {
    const response = await handler(post(url, token));
    assertEquals(response.status, 401);
    assertEquals(await response.json(), { error: 'unauthorized' });
  }
  assertEquals(calls, []);
});

Deno.test('a reason that is not one of the codes, or a body that is not JSON, is refused', async () => {
  const { handler, calls } = setUp();
  const notJson = new Request(url, {
    method: 'POST',
    headers: { authorization: 'Bearer fresh', 'content-type': 'text/plain' },
    body: 'reason',
  });

  for (
    const request of [
      // Free text could carry personal data into a table kept for good.
      post(url, 'fresh', { reason: 'Przechodzę do Jana Kowalskiego' }),
      post(url, 'fresh', { reason: 'TOO_EXPENSIVE' }),
      post(url, 'fresh', { reason: '' }),
      // The operator's code, not the app's.
      post(url, 'fresh', { reason: 'email_request' }),
      post(url, 'fresh', { reason: 7 }),
      post(url, 'fresh', { reason: ['other'] }),
      notJson,
    ]
  ) {
    const response = await handler(request);
    assertEquals(response.status, 400);
    assertEquals(await response.json(), { error: 'invalid_request' });
  }
  assertEquals(calls, []);
});

Deno.test('every code is kept as it is', async () => {
  const { handler, calls } = setUp();

  for (const reason of deletionReasons) {
    assertEquals((await handler(post(url, 'fresh', { reason }))).status, 200);
  }
  assertEquals(calls, deletionReasons.map((reason) => `${userId} ${reason}`));
});

Deno.test('the token check failing on our side is a 500 and deletes nothing', async () => {
  const { handler, calls, logs } = setUp({
    claims: { data: null, error: { message: 'auth server down', status: 503 } },
  });

  const response = await handler(post(url, 'fresh'));

  assertEquals(response.status, 500);
  assertEquals(calls, []);
  assertEquals(logs, ['delete-account: getClaims: auth server down']);
});

Deno.test('a failed transaction is a 500, so the app calls again', async () => {
  const { handler, calls, logs } = setUp({ deletion: { data: null, error: { message: 'deadlock detected' } } });

  const response = await handler(post(url, 'fresh'));

  assertEquals(response.status, 500);
  assertEquals(await response.json(), { error: 'server_error' });
  assertEquals(calls, [`${userId} null`]);
  assertEquals(logs, ['delete-account: delete_account: deadlock detected']);
});

Deno.test('a deletion that gives an address sends one mail to it, after the deletion', async () => {
  const { handler, calls, work, logs } = setUp({ deletion: deleted });

  const response = await handler(post(url, 'fresh'));

  assertEquals(response.status, 200);
  assertEquals(await response.json(), { status: 'deleted' });
  assertEquals(calls, [`${userId} null`, `mail ${address}`]);
  assertEquals(work.length, 1);
  await Promise.all(work);
  assertEquals(logs, []);
});

Deno.test('a failed deletion, a 401 and a 403 send no mail', async () => {
  const failed = setUp({ deletion: { data: address, error: { message: 'deadlock detected' } } });
  const refused = setUp({ deletion: deleted });

  assertEquals((await failed.handler(post(url, 'fresh'))).status, 500);
  assertEquals((await refused.handler(post(url, 'forged'))).status, 401);
  assertEquals((await refused.handler(post(url, 'stale'))).status, 403);

  assertEquals(failed.work, []);
  assertEquals(refused.calls, []);
  assertEquals(refused.work, []);
});

Deno.test('a call that deleted nothing sends no mail', async () => {
  for (const data of [null, '']) {
    const { handler, calls, work } = setUp({ deletion: { data, error: null } });

    assertEquals((await handler(post(url, 'fresh'))).status, 200);
    assertEquals(calls, [`${userId} null`]);
    assertEquals(work, []);
  }
});

Deno.test('the answer does not wait for a mail that never ends', async () => {
  const { handler, work } = setUp({ deletion: deleted, send: () => new Promise(() => {}) });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(work.length, 1);
});

Deno.test('a mail that fails is a 200 and one log line without the address', async () => {
  const error = new Error(`rejected recipient ${address}`);
  const sends: NonNullable<DeleteDeps['sendConfirmation']>[] = [
    () => Promise.reject(error),
    () => {
      throw error;
    },
  ];

  for (const send of sends) {
    const { handler, work, logs } = setUp({ deletion: deleted, send });

    assertEquals((await handler(post(url, 'fresh'))).status, 200);
    await Promise.all(work);
    assertEquals(logs, [notSent]);
  }
});

Deno.test('a mail the provider refuses is logged with its status only', async () => {
  const error = new EmailGatewayError(`rejected recipient ${address}`, false, false, '400 invalid_parameter');
  const { handler, work, logs } = setUp({ deletion: deleted, send: () => Promise.reject(error) });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  await Promise.all(work);
  assertEquals(logs, [`${notSent}: 400 invalid_parameter`]);
});

Deno.test('a runtime that refuses background work is still a 200', async () => {
  const { handler, logs } = setUp({
    deletion: deleted,
    background: () => {
      throw new Error(`no background for ${address}`);
    },
  });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(logs, [notSent]);
});

Deno.test('without mail set up the account is deleted and nothing is started', async () => {
  const { handler, work, logs } = setUp({ deletion: deleted, send: null });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(work, []);
  assertEquals(logs, []);
});

Deno.test('only POST', async () => {
  const { handler } = setUp();
  assertEquals((await handler(new Request(url, { headers: { authorization: 'Bearer fresh' } }))).status, 405);
});

Deno.test('re-authentication reads the password entry of amr, not iat', () => {
  const at = (secondsAgo: number, method = 'password') => ({ amr: [{ method, timestamp: nowSeconds - secondsAgo }] });

  assertEquals(isRecentPasswordSignIn(at(0), now), true);
  assertEquals(isRecentPasswordSignIn(at(reauthenticationSeconds), now), true);
  assertEquals(isRecentPasswordSignIn(at(-30), now), true, 'a little clock skew');
  assertEquals(isRecentPasswordSignIn(at(reauthenticationSeconds + 1), now), false);
  // A refreshed token: a new iat, the old password timestamp.
  assertEquals(isRecentPasswordSignIn({ iat: nowSeconds, ...at(86400) }, now), false);
  assertEquals(isRecentPasswordSignIn(at(0, 'otp'), now), false);
  assertEquals(
    isRecentPasswordSignIn({ amr: [{ method: 'otp', timestamp: nowSeconds }, ...at(10).amr] }, now),
    true,
  );
});

Deno.test('a missing or malformed amr fails closed', () => {
  for (
    const claims of [
      {},
      { amr: 'password' },
      { amr: ['password'] },
      { amr: [null] },
      { amr: [{ method: 'password' }] },
      { amr: [{ method: 'password', timestamp: String(nowSeconds) }] },
    ]
  ) {
    assertEquals(isRecentPasswordSignIn(claims, now), false, JSON.stringify(claims));
  }
});

/** Records the ids it is asked to delete. */
function fakeEraser(result: () => Promise<void> = () => Promise.resolve()) {
  const ids: string[] = [];
  const erase = (id: string) => {
    ids.push(id);
    return result();
  };
  return { ids, erase };
}

const notErased = `delete-account: PostHog did not delete ${userId}`;

Deno.test('every successful deletion deletes the analytics once, with or without an address', async () => {
  for (const data of [address, null, '']) {
    const { ids, erase } = fakeEraser();
    const { handler, work, logs } = setUp({ deletion: { data, error: null }, erase });

    assertEquals((await handler(post(url, 'fresh'))).status, 200);
    await Promise.all(work);
    assertEquals(ids, [userId]);
    assertEquals(logs, []);
  }
});

Deno.test('the answer does not wait for an analytics delete that never ends', async () => {
  const { handler, work } = setUp({ erase: () => new Promise(() => {}) });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(work.length, 1);
});

Deno.test('a failed analytics delete is one log line with the id, and the mail still goes out', async () => {
  const error = new Error('posthog down');
  const failures = [
    () => Promise.reject(error),
    () => {
      throw error;
    },
  ];

  for (const failure of failures) {
    const { handler, calls, work, logs } = setUp({ deletion: deleted, erase: failure });

    assertEquals((await handler(post(url, 'fresh'))).status, 200);
    await Promise.all(work);
    assertEquals(calls, [`${userId} null`, `mail ${address}`]);
    assertEquals(logs, [notErased]);
  }
});

Deno.test('a failed mail does not stop the analytics delete', async () => {
  const sends: NonNullable<DeleteDeps['sendConfirmation']>[] = [
    () => Promise.reject(new Error('mail down')),
    () => {
      throw new Error('mail down');
    },
  ];

  for (const send of sends) {
    const { ids, erase } = fakeEraser();
    const { handler, work, logs } = setUp({ deletion: deleted, send, erase });

    assertEquals((await handler(post(url, 'fresh'))).status, 200);
    await Promise.all(work);
    assertEquals(ids, [userId]);
    assertEquals(logs, [notSent]);
  }
});

Deno.test('background work refused for the mail is still asked for the analytics delete', async () => {
  const work: Promise<void>[] = [];
  let asked = 0;
  const { ids, erase } = fakeEraser();
  const { handler, logs } = setUp({
    deletion: deleted,
    erase,
    background: (promise) => {
      if (++asked === 1) throw new Error('refused');
      work.push(promise);
    },
  });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  await Promise.all(work);
  assertEquals(ids, [userId]);
  assertEquals(work.length, 1);
  assertEquals(logs, [notSent]);
});

Deno.test('a failed deletion, a 401 and a 403 keep the analytics', async () => {
  const { ids, erase } = fakeEraser();
  const failed = setUp({ deletion: { data: null, error: { message: 'deadlock detected' } }, erase });
  const refused = setUp({ erase });

  assertEquals((await failed.handler(post(url, 'fresh'))).status, 500);
  assertEquals((await refused.handler(post(url, 'forged'))).status, 401);
  assertEquals((await refused.handler(post(url, 'stale'))).status, 403);

  assertEquals(ids, []);
});

Deno.test('without PostHog set up the account is deleted and nothing is started', async () => {
  const { handler, work, logs } = setUp({ erase: null });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(work, []);
  assertEquals(logs, []);
});

Deno.test('a runtime that refuses all background work is still a 200 with a line for each side', async () => {
  const { erase } = fakeEraser();
  const { handler, logs } = setUp({
    deletion: deleted,
    erase,
    background: () => {
      throw new Error('refused');
    },
  });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals(logs, [notSent, notErased]);
});
