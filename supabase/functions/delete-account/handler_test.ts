import { assertEquals } from 'jsr:@std/assert@1';
import type { Answer } from '../_shared/auth.ts';
import { fakeGetClaims, now, nowSeconds, post, userClaims, userId } from '../_shared/auth_testing.ts';
import { createDeleteHandler, deletionReasons, isRecentPasswordSignIn, reauthenticationSeconds } from './handler.ts';

const url = 'https://api.example.com/functions/v1/delete-account';
const ok: Answer<unknown> = { data: null, error: null };

/** [answers.claims] replaces the token check's answer for every token. */
function setUp(answers: { claims?: Answer<never>; deletion?: Answer<unknown> } = {}) {
  const calls: string[] = [];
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
    now: () => now,
    log: (line) => logs.push(line),
  });
  return { handler, calls, logs };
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
