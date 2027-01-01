import { assertEquals } from 'jsr:@std/assert@1';
import type { Answer } from '../_shared/auth.ts';
import { fakeGetClaims, post, userClaims, userId } from '../_shared/auth_testing.ts';
import { createRedeemHandler, normalizePromoCode, type RedeemDeps } from './handler.ts';

const url = 'https://api.example.com/functions/v1/redeem-promo';
const typed = 'rewi 7k3m 9qzt';
const stored = 'REWI-7K3M-9QZT';

type Outcome = Awaited<ReturnType<RedeemDeps['redeem']>>;

const answer = (status: string, paidUntil: string | null = null): Outcome => ({
  data: { status, paid_until: paidUntil },
  error: null,
});

/** [answers.claims] replaces the token check's answer for every token. */
function setUp(answers: { claims?: Answer<never>; redeem?: () => Promise<Outcome> } = {}) {
  const calls: string[] = [];
  const logs: string[] = [];
  const tokens = fakeGetClaims({ fresh: userClaims(), anon: { role: 'anon' } });
  const handler = createRedeemHandler({
    getClaims: answers.claims ? () => Promise.resolve(answers.claims!) : tokens,
    redeem: (id, code) => {
      calls.push(`${id} ${code}`);
      return answers.redeem?.() ?? Promise.resolve(answer('redeemed', '2027-03-30'));
    },
    log: (line) => logs.push(line),
  });
  return { handler, calls, logs };
}

async function assertAnswer(response: Response, status: number, body: unknown) {
  assertEquals(response.status, status);
  assertEquals(await response.json(), body);
}

Deno.test('a redeemed code answers with the date; the id comes from the token, never the body', async () => {
  const { handler, calls, logs } = setUp();
  const body = { code: typed, user_id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' };

  await assertAnswer(await handler(post(url, 'fresh', body)), 200, { status: 'redeemed', paid_until: '2027-03-30' });
  assertEquals(calls, [`${userId} ${stored}`]);
  assertEquals(logs, []);
});

Deno.test('each refusal of the database has its status', async () => {
  for (
    const [refusal, status] of [
      ['unknown_code', 404],
      ['code_used', 409],
      ['unconfirmed', 409],
      ['account_redeemed', 409],
      ['rate_limited', 429],
    ] as const
  ) {
    const { handler, logs } = setUp({ redeem: () => Promise.resolve(answer(refusal)) });

    await assertAnswer(await handler(post(url, 'fresh', { code: typed })), status, { error: refusal });
    assertEquals(logs, []);
  }
});

Deno.test('what cannot be a code is unknown, without a database call', async () => {
  const { handler, calls } = setUp();

  await assertAnswer(await handler(post(url, 'fresh', { code: 'REWI-123' })), 404, { error: 'unknown_code' });
  assertEquals(calls, []);
});

Deno.test('a body that is not JSON, or a code that is not a string, is refused', async () => {
  const { handler, calls } = setUp();
  const notJson = new Request(url, {
    method: 'POST',
    headers: { authorization: 'Bearer fresh', 'content-type': 'text/plain' },
    body: stored,
  });

  for (const request of [notJson, post(url, 'fresh'), post(url, 'fresh', {}), post(url, 'fresh', { code: 7 })]) {
    await assertAnswer(await handler(request), 400, { error: 'invalid_request' });
  }
  assertEquals(calls, []);
});

Deno.test('no token, an invalid one, or the anon key is a 401 and redeems nothing', async () => {
  const { handler, calls } = setUp();

  for (const token of [null, 'forged', 'anon']) {
    await assertAnswer(await handler(post(url, token, { code: typed })), 401, { error: 'unauthorized' });
  }
  assertEquals(calls, []);
});

Deno.test('only POST', async () => {
  const { handler } = setUp();
  const get = new Request(url, { headers: { authorization: 'Bearer fresh' } });

  await assertAnswer(await handler(get), 405, { error: 'method_not_allowed' });
});

Deno.test('anything else is a 500, and the log never holds the code', async () => {
  const echo = `bad input ${stored}`;
  const failures: [Parameters<typeof setUp>[0], string][] = [
    [
      { redeem: () => Promise.resolve({ data: null, error: { code: 'P0002', message: echo } }) },
      'redeem-promo: redeem_promo failed (P0002)',
    ],
    [{ redeem: () => Promise.resolve(answer('something_new')) }, 'redeem-promo: redeem_promo failed (no code)'],
    [{ redeem: () => Promise.reject(new Error(echo)) }, 'redeem-promo: request failed'],
    [{ claims: { data: null, error: { message: echo, status: 503 } } }, 'redeem-promo: request failed'],
  ];

  for (const [answers, line] of failures) {
    const { handler, logs } = setUp(answers);

    await assertAnswer(await handler(post(url, 'fresh', { code: typed })), 500, { error: 'server_error' });
    assertEquals(logs, [line]);
  }
});

Deno.test('a code is read however it is typed', () => {
  for (const input of ['REWI-7K3M-9QZT', 'rewi 7k3m 9qzt', '7k3m9qzt', '7K3M–9QZT']) {
    assertEquals(normalizePromoCode(input), stored, input);
  }
  assertEquals(normalizePromoCode('rewi-oil0-0000'), 'REWI-0110-0000');
});

Deno.test('what cannot be a code gives null', () => {
  for (const input of ['', '7K3M9QZ', '7K3M9QZTT', '7K3M9QZU', '7K3M9QZTŁ']) {
    assertEquals(normalizePromoCode(input), null, input);
  }
});
