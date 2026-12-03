import { assertEquals } from 'jsr:@std/assert@1';
import type { Answer } from '../_shared/auth.ts';
import { fakeGetClaims, now, nowSeconds, post, userClaims, userId } from '../_shared/auth_testing.ts';
import { createDeleteHandler, isRecentPasswordSignIn, reauthenticationSeconds } from './handler.ts';

const url = 'https://api.example.com/functions/v1/delete-account';
const ok: Answer<unknown> = { data: null, error: null };

function setUp(answers: { data?: Answer<unknown>; auth?: Answer<unknown> } = {}) {
  const calls: string[] = [];
  const logs: string[] = [];
  const handler = createDeleteHandler({
    getClaims: fakeGetClaims({
      fresh: userClaims(10),
      stale: userClaims(reauthenticationSeconds + 1),
      anon: { role: 'anon' },
    }),
    deleteAccountData: (id, reason) => {
      calls.push(`data ${id} ${reason}`);
      return Promise.resolve(answers.data ?? ok);
    },
    deleteAuthUser: (id) => {
      calls.push(`auth ${id}`);
      return Promise.resolve(answers.auth ?? ok);
    },
    now: () => now,
    log: (line) => logs.push(line),
  });
  return { handler, calls, logs };
}

Deno.test('a fresh password sign-in deletes the data, then the auth user, then answers', async () => {
  const { handler, calls } = setUp();

  const response = await handler(post(url, 'fresh', { reason: 'too_expensive' }));

  assertEquals(response.status, 200);
  assertEquals(await response.json(), { status: 'deleted' });
  assertEquals(calls, [`data ${userId} too_expensive`, `auth ${userId}`]);
});

Deno.test('the body is optional; the id never comes from it', async () => {
  const { handler, calls } = setUp();

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
  assertEquals((await handler(post(url, 'fresh', { user_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' }))).status, 200);
  assertEquals(calls, [`data ${userId} null`, `auth ${userId}`, `data ${userId} null`, `auth ${userId}`]);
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

Deno.test('a reason that is not a short string, or a body that is not JSON, is refused', async () => {
  const { handler, calls } = setUp();
  const notJson = new Request(url, {
    method: 'POST',
    headers: { authorization: 'Bearer fresh', 'content-type': 'text/plain' },
    body: 'reason',
  });

  for (const request of [post(url, 'fresh', { reason: 'x'.repeat(201) }), post(url, 'fresh', { reason: 7 }), notJson]) {
    const response = await handler(request);
    assertEquals(response.status, 400);
    assertEquals(await response.json(), { error: 'invalid_request' });
  }
  assertEquals(calls, []);
});

Deno.test('a reason of exactly 200 characters is kept', async () => {
  const { handler, calls } = setUp();

  assertEquals((await handler(post(url, 'fresh', { reason: 'x'.repeat(200) }))).status, 200);
  assertEquals(calls[0], `data ${userId} ${'x'.repeat(200)}`);
});

Deno.test('the token check failing on our side is a 500 and deletes nothing', async () => {
  const calls: string[] = [];
  const logs: string[] = [];
  const handler = createDeleteHandler({
    getClaims: () => Promise.resolve({ data: null, error: { message: 'auth server down', status: 503 } }),
    deleteAccountData: () => {
      calls.push('data');
      return Promise.resolve(ok);
    },
    deleteAuthUser: () => {
      calls.push('auth');
      return Promise.resolve(ok);
    },
    log: (line) => logs.push(line),
  });

  const response = await handler(post(url, 'fresh'));

  assertEquals(response.status, 500);
  assertEquals(calls, []);
  assertEquals(logs, ['delete-account: getClaims: auth server down']);
});

Deno.test('a failed data transaction is a 500 and leaves the auth user', async () => {
  const { handler, calls, logs } = setUp({ data: { data: null, error: { message: 'deadlock detected' } } });

  const response = await handler(post(url, 'fresh'));

  assertEquals(response.status, 500);
  assertEquals(await response.json(), { error: 'server_error' });
  assertEquals(calls, [`data ${userId} null`]);
  assertEquals(logs, ['delete-account: delete_account: deadlock detected']);
});

Deno.test('a failed auth delete is a 500, so the app calls again', async () => {
  const { handler } = setUp({ auth: { data: null, error: { message: 'unavailable', status: 503 } } });

  assertEquals((await handler(post(url, 'fresh'))).status, 500);
});

Deno.test('an auth user already gone counts as deleted (a retry after a lost answer)', async () => {
  const { handler } = setUp({ auth: { data: null, error: { message: 'User not found', status: 404 } } });

  assertEquals((await handler(post(url, 'fresh'))).status, 200);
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
