import { assertEquals, assertRejects } from 'jsr:@std/assert@1';
import { signedInUser } from './auth.ts';
import { fakeGetClaims, post, userClaims, userId } from './auth_testing.ts';

const url = 'https://api.example.com/functions/v1/x';

Deno.test('a valid user token gives the user, with the id from the verified claims', async () => {
  const getClaims = fakeGetClaims({ good: userClaims() });

  const user = await signedInUser(post(url, 'good', { user_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' }), getClaims);

  assertEquals(user?.id, userId);
  assertEquals(user?.token, 'good');
  assertEquals(getClaims.calls, ['good']);
});

Deno.test('no bearer token is no user, and nothing is verified', async () => {
  const getClaims = fakeGetClaims({});

  assertEquals(await signedInUser(post(url, null), getClaims), null);
  const basic = new Request(url, { method: 'POST', headers: { authorization: 'Basic abc' } });
  assertEquals(await signedInUser(basic, getClaims), null);
  assertEquals(getClaims.calls, []);
});

Deno.test('an invalid or expired token is no user', async () => {
  assertEquals(await signedInUser(post(url, 'forged'), fakeGetClaims({})), null);
  for (const status of [401, 403]) {
    const refused = () => Promise.resolve({ data: null, error: { message: 'refused', status } });
    assertEquals(await signedInUser(post(url, 'stale'), refused), null, String(status));
  }
});

Deno.test('a valid token that is not a signed-in user is no user', async () => {
  const getClaims = fakeGetClaims({
    anon: { role: 'anon' },
    service: { role: 'service_role' },
    anonymous: { ...userClaims(), is_anonymous: true },
    noSub: { ...userClaims(), sub: undefined },
    badSub: { ...userClaims(), sub: 'not-a-uuid' },
  });

  for (const token of ['anon', 'service', 'anonymous', 'noSub', 'badSub']) {
    assertEquals(await signedInUser(post(url, token), getClaims), null, token);
  }
});

Deno.test('the check failing on our side throws instead of calling the token invalid', async () => {
  for (const status of [undefined, 0, 429, 500, 503]) {
    const getClaims = () => Promise.resolve({ data: null, error: { message: 'auth server down', status } });
    await assertRejects(() => signedInUser(post(url, 'good'), getClaims), Error, 'auth server down');
  }
});
