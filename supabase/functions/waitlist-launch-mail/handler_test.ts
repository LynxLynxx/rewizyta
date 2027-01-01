import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1';
import { ConsoleEmailGateway } from '../_shared/email/console_email_gateway.ts';
import { type EmailGateway, EmailGatewayError, type EmailMessage } from '../_shared/email/email_gateway.ts';
import { mailLinks } from '../_shared/waitlist/mails.ts';
import { FakeWaitlistStore, testConfig } from '../_shared/waitlist/testing.ts';
import type { LaunchRecipient } from '../_shared/waitlist/waitlist_store.ts';
import { createLaunchMailHandler } from './handler.ts';

const url = 'https://api.example.com/functions/v1/waitlist-launch-mail';
const secret = 'test-launch-secret';

function recipient(n: number): LaunchRecipient {
  return { id: `row-${n}`, email: `person${n}@example.com`, promoCode: `CODE-${n}`, unsubscribeToken: `token-${n}` };
}

const permanent = (to: string) => new EmailGatewayError(`provider refused ${to}`, false);
const retryable = (to: string) => new EmailGatewayError(`provider busy for ${to}`, true);

/**
 * [fail] gets the mail's number (from 1) and returns what that send rejects
 * with; nothing means it goes out.
 */
function setUp(
  { recipients = 3, fail = () => undefined, store = new FakeWaitlistStore(), now }: {
    recipients?: number;
    fail?: (n: number, message: EmailMessage) => Error | undefined;
    store?: FakeWaitlistStore;
    now?: () => number;
  } = {},
) {
  store.launchRecipients = Array.from({ length: recipients }, (_, i) => recipient(i + 1));
  const delivered = new ConsoleEmailGateway(() => {});
  let attempts = 0;
  const email: EmailGateway = {
    send: (message) => {
      const error = fail(++attempts, message);
      return error === undefined ? delivered.send(message) : Promise.reject(error);
    },
  };
  const logs: string[] = [];
  const handler = createLaunchMailHandler({
    store,
    email,
    config: testConfig,
    secret,
    log: (message) => logs.push(message),
    now,
  });
  const run = async (body?: unknown) => {
    const response = await handler(request(body));
    return { status: response.status, body: await response.json() };
  };
  return { store, delivered, logs, handler, run };
}

function request(body?: unknown, authorization: string | null = `Bearer ${secret}`): Request {
  const headers: Record<string, string> = {};
  if (body !== undefined) headers['content-type'] = 'application/json';
  if (authorization !== null) headers.authorization = authorization;
  return new Request(url, { method: 'POST', headers, body: body === undefined ? undefined : JSON.stringify(body) });
}

const result = (sent: number, failed: number, stopped: boolean, done: boolean) => ({
  status: 200,
  body: { sent, failed, stopped, done },
});

const serverError = { status: 500, body: { error: 'server_error' } };

Deno.test('S60: batches go on where they stopped, each mail with its own code and unsubscribe link', async () => {
  const { delivered, run } = setUp();

  assertEquals(await run({ limit: 2 }), result(2, 0, false, false));
  assertEquals(delivered.sent.length, 2);
  assertEquals(await run({ limit: 2 }), result(1, 0, false, true));

  assertEquals(delivered.sent.length, 3);
  for (const [i, mail] of delivered.sent.entries()) {
    const { email, promoCode, unsubscribeToken } = recipient(i + 1);
    const links = mailLinks(testConfig, { confirm: null, unsubscribe: unsubscribeToken });
    assertEquals(mail.to, { email });
    assertEquals(mail.from, testConfig.from);
    assertEquals(mail.replyTo, testConfig.replyTo);
    assertStringIncludes(mail.text, promoCode);
    assertStringIncludes(mail.html, promoCode);
    assertStringIncludes(mail.text, links.unsubscribePage);
    assertEquals(mail.headers['List-Unsubscribe'], `<${links.unsubscribeEndpoint}>`);
    assertEquals(mail.headers['List-Unsubscribe-Post'], 'List-Unsubscribe=One-Click');
  }
});

Deno.test('the limit is 50 when the body or the field is left out', async () => {
  for (const body of [undefined, {}]) {
    const { delivered, run } = setUp({ recipients: 60 });

    assertEquals(await run(body), result(50, 0, false, false));
    assertEquals(delivered.sent.length, 50);
  }
});

Deno.test('a limit of 1 and of 100 are accepted', async () => {
  const { run } = setUp({ recipients: 101 });

  assertEquals(await run({ limit: 1 }), result(1, 0, false, false));
  assertEquals(await run({ limit: 100 }), result(100, 0, false, false));
});

Deno.test('an empty list is done', async () => {
  const { run } = setUp({ recipients: 0 });

  assertEquals(await run(), result(0, 0, false, true));
});

Deno.test('S61: a retryable error releases that address and stops the run', async () => {
  const { store, delivered, run } = setUp({ fail: (n, m) => n === 2 ? retryable(m.to.email) : undefined });

  assertEquals(await run(), result(1, 0, true, false));
  assertEquals(store.released, ['row-2']);

  assertEquals(await run(), result(2, 0, false, true));
  assertEquals(delivered.sent.map((mail) => mail.to.email), [1, 2, 3].map((n) => recipient(n).email));
});

Deno.test('S62: a refusal between two sent mails stays marked and counts as failed', async () => {
  const { store, run } = setUp({ fail: (n, m) => n === 2 ? permanent(m.to.email) : undefined });

  assertEquals(await run(), result(2, 1, false, true));
  assertEquals(store.released, []);
  assertEquals(await store.claimLaunchMail(), null);
});

Deno.test('S62: three refusals in a row stop the run and release all three', async () => {
  const { store, run } = setUp({ recipients: 5, fail: (n, m) => n > 1 ? permanent(m.to.email) : undefined });

  assertEquals(await run(), result(1, 3, true, false));
  assertEquals(store.released, ['row-2', 'row-3', 'row-4']);
});

Deno.test('a sent mail starts the count of refusals again', async () => {
  const { store, run } = setUp({
    recipients: 6,
    fail: (n, m) => n === 3 || n === 6 ? undefined : permanent(m.to.email),
  });

  assertEquals(await run(), result(2, 4, false, true));
  assertEquals(store.released, []);
});

Deno.test('a refusal with no sent mail after it is released, so the run is not done', async () => {
  const { store, run } = setUp({ recipients: 2, fail: (n, m) => n === 2 ? permanent(m.to.email) : undefined });

  assertEquals(await run(), result(1, 1, false, false));
  assertEquals(store.released, ['row-2']);
});

Deno.test('a retryable error also releases the refusals before it', async () => {
  const { store, run } = setUp({
    fail: (n, m) => n === 1 ? permanent(m.to.email) : n === 2 ? retryable(m.to.email) : undefined,
  });

  assertEquals(await run(), result(0, 1, true, false));
  assertEquals(store.released, ['row-2', 'row-1']);
});

Deno.test('S63: a missing or wrong secret is refused before the body is read', async () => {
  const { store, delivered, handler } = setUp();

  for (const authorization of [null, 'Bearer wrong', `Bearer ${secret}x`, secret, `Basic ${secret}`, 'Bearer']) {
    const unauthorized = request({ limit: 1 }, authorization);
    const response = await handler(unauthorized);

    assertEquals(response.status, 401);
    assertEquals(await response.json(), { error: 'unauthorized' });
    assertEquals(unauthorized.bodyUsed, false);
  }
  assertEquals(delivered.sent.length, 0);
  assertEquals(await store.claimLaunchMail(), recipient(1));
});

Deno.test('S63: another method and a bad body are refused', async () => {
  const { store, delivered, handler, run } = setUp();

  const get = await handler(new Request(url));
  assertEquals(get.status, 405);
  assertEquals(await get.json(), { error: 'method_not_allowed' });

  for (const body of [{ limit: 0 }, { limit: 101 }, { limit: '5' }, { limit: 1.5 }, { limit: null }, [1]]) {
    assertEquals(await run(body), { status: 400, body: { error: 'invalid_request' } });
  }
  assertEquals(delivered.sent.length, 0);
  assertEquals(await store.claimLaunchMail(), recipient(1));
});

Deno.test('no CORS headers: no browser calls it', async () => {
  const { handler } = setUp();
  const browser = request();
  browser.headers.set('origin', testConfig.siteUrl);

  const response = await handler(browser);

  assertEquals(response.headers.get('access-control-allow-origin'), null);
});

Deno.test('a mail that may have been sent stays marked and ends the run', async () => {
  const { store, logs, run } = setUp({
    recipients: 4,
    fail: (n, m) =>
      n === 1
        ? permanent(m.to.email)
        : n === 2
        ? new EmailGatewayError(`no id for ${m.to.email}`, false, true)
        : undefined,
  });

  assertEquals(await run(), result(0, 2, true, false));
  assertEquals(store.released, ['row-1']);
  assert(logs.includes('waitlist-launch-mail: row-2 may have been sent, stays marked'));
});

Deno.test('no claim after 100 seconds, and the refusals are released', async () => {
  let elapsed = 0;
  const { store, delivered, run } = setUp({
    recipients: 5,
    now: () => elapsed,
    fail: (n, m) => {
      elapsed += 40_000;
      return n === 3 ? permanent(m.to.email) : undefined;
    },
  });

  assertEquals(await run(), result(2, 1, true, false));
  assertEquals(delivered.sent.length, 2);
  assertEquals(store.released, ['row-3']);
});

Deno.test('each row id is logged before its send', async () => {
  const seen: string[] = [];
  const { logs, run } = setUp({
    recipients: 2,
    fail: () => {
      seen.push(logs.at(-1)!);
      return undefined;
    },
  });

  await run();

  assertEquals(seen, ['waitlist-launch-mail: sending row-1', 'waitlist-launch-mail: sending row-2']);
});

Deno.test('a failing first claim is a logged 500', async () => {
  const { store, logs, run } = setUp();
  store.failWith = new Error('connection refused');

  assertEquals(await run(), serverError);
  assertStringIncludes(logs[0], 'connection refused');
});

/** Rejects the claim number [failingClaim], and only that one. */
class FailingClaimStore extends FakeWaitlistStore {
  private claims = 0;

  constructor(private readonly failingClaim: number) {
    super();
  }

  override claimLaunchMail(): Promise<LaunchRecipient | null> {
    return ++this.claims === this.failingClaim ? Promise.reject(new Error('connection lost')) : super.claimLaunchMail();
  }
}

Deno.test('a claim failing mid-run still releases the refused addresses', async () => {
  const { store, logs, run } = setUp({
    store: new FailingClaimStore(3),
    fail: (n, m) => n === 2 ? permanent(m.to.email) : undefined,
  });

  assertEquals(await run(), serverError);
  assertEquals(store.released, ['row-2']);
  assertStringIncludes(logs.at(-1)!, 'sent 1, failed 1, released 1');
});

Deno.test('an unknown send error keeps that address marked and releases the refused ones', async () => {
  const { store, delivered, run } = setUp({
    fail: (n, m) => n === 1 ? permanent(m.to.email) : n === 2 ? new TypeError(`broke on ${m.to.email}`) : undefined,
  });

  assertEquals(await run(), serverError);
  assertEquals(delivered.sent.length, 0);
  assertEquals(store.released, ['row-1']);
});

Deno.test('a failing release does not stop the others and is a 500', async () => {
  const store = new FakeWaitlistStore();
  const { logs, run } = setUp({
    store,
    fail: (n, m) => {
      // The database goes away just before the third refusal ends the run.
      if (n === 3) store.failWith = new Error('connection refused');
      return permanent(m.to.email);
    },
  });

  assertEquals(await run(), serverError);
  assertEquals(store.released, ['row-1', 'row-2', 'row-3']);
  for (const id of store.released) assert(logs.some((line) => line.includes(`release of ${id} failed`)));
});

Deno.test("the logs never hold an address, a token, a code or the provider's error text", async () => {
  const leaky = (to: EmailMessage) => `secret-detail ${to.to.email} ${to.text} ${to.unsubscribeUrl}`;
  const store = new FakeWaitlistStore();
  const scenarios = [
    setUp({ fail: (_, m) => new EmailGatewayError(leaky(m), false) }),
    setUp({ fail: (_, m) => new EmailGatewayError(leaky(m), true) }),
    setUp({ fail: (_, m) => new Error(leaky(m)) }),
    setUp({
      store,
      fail: (_, m) => {
        store.failWith = new Error('connection refused');
        return new EmailGatewayError(leaky(m), true);
      },
    }),
    setUp(),
  ];
  for (const { run } of scenarios) await run();

  const logs = scenarios.flatMap((scenario) => scenario.logs).join('\n');
  assertStringIncludes(logs, 'row-1');
  for (const private_ of ['secret-detail', '@example.com', 'token-', 'CODE-', secret]) {
    assert(!logs.includes(private_), `the logs hold "${private_}"`);
  }
});

Deno.test("S429: the line of an unsent mail names the vendor's status", async () => {
  const { logs, run } = setUp({
    recipients: 1,
    fail: () => new EmailGatewayError('vendor text', false, false, '400 invalid_parameter'),
  });

  await run();

  assert(logs.includes('waitlist-launch-mail: row-1 not sent (permanent): 400 invalid_parameter'), logs.join('\n'));
  assert(!logs.join('\n').includes('vendor text'));
});
