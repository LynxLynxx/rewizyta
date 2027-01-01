import { assert, assertEquals } from 'jsr:@std/assert@1';
import type { ClaimedSms, SmsQueueStore } from '../_shared/reminders/reminder_store.ts';
import { ConsoleSmsGateway } from '../_shared/sms/console_sms_gateway.ts';
import { type SmsGateway, SmsGatewayError, type SmsMessage } from '../_shared/sms/sms_gateway.ts';
import { createSendPendingSmsHandler } from './handler.ts';

const url = 'https://api.example.com/functions/v1/send-pending-sms';
const secret = 'test-jobs-secret';
const phone = '+48601234567';
const body = 'Your inspection is due soon.';

const claimed = (n: number): ClaimedSms => ({ id: `id-${n}`, user_id: 'user', phone, body, sender: null });

type Step = 'settle' | 'claim' | 'finish' | 'release';

/** `claim_due_sms` in memory: a claim takes the row out, a release puts it back. */
class FakeQueue implements SmsQueueStore {
  settled = 0;
  claims = 0;
  /** The `billing` of every claim, the empty ones included. */
  readonly billing: boolean[] = [];
  readonly finished: [string, string | null, string | null][] = [];
  readonly released: string[] = [];
  readonly pending: ClaimedSms[];

  constructor(rows = 3, private readonly failsIn?: Step) {
    this.pending = Array.from({ length: rows }, (_, i) => claimed(i + 1));
  }

  settleDueSms(): Promise<void> {
    this.settled++;
    return this.answer('settle', undefined);
  }

  claimDueSms(billing: boolean): Promise<ClaimedSms | null> {
    this.billing.push(billing);
    if (this.failsIn === 'claim') return this.answer('claim', null);
    const sms = this.pending.shift() ?? null;
    if (sms !== null) this.claims++;
    return Promise.resolve(sms);
  }

  finishDueSms(id: string, providerMessageId: string | null, error: string | null): Promise<void> {
    this.finished.push([id, providerMessageId, error]);
    return this.answer('finish', undefined);
  }

  releaseDueSms(id: string): Promise<void> {
    if (this.failsIn === 'release') return this.answer('release', undefined);
    this.released.push(id);
    this.pending.push(claimed(Number(id.slice(3))));
    return Promise.resolve();
  }

  private answer<T>(step: Step, value: T): Promise<T> {
    return this.failsIn === step ? Promise.reject(new Error(`${step}_due_sms: boom`)) : Promise.resolve(value);
  }
}

// Gateway messages carry the number and the text, so a leak into a log shows.
const final = () => new SmsGatewayError(`refused ${phone} ${body}`, false);
const retryable = () => new SmsGatewayError(`busy ${phone} ${body}`, true);
const alreadySent = () => new SmsGatewayError(`duplicate ${phone} ${body}`, false, true);
const unknown = () => new TypeError(`bug ${phone} ${body}`);

/** [fail] gets the send's number (from 1); what it returns, that send rejects with. */
function setUp(
  { queue = new FakeQueue(), fail = () => undefined, now, billing = true }: {
    queue?: FakeQueue;
    fail?: (n: number) => Error | undefined;
    now?: () => number;
    billing?: boolean;
  } = {},
) {
  const messages: SmsMessage[] = [];
  const delivered = new ConsoleSmsGateway(() => {});
  const gateway: SmsGateway = {
    send: (message) => {
      messages.push(message);
      const error = fail(messages.length);
      return error === undefined ? delivered.send(message) : Promise.reject(error);
    },
  };
  const logs: string[] = [];
  const handler = createSendPendingSmsHandler({
    store: queue,
    gateway,
    secret,
    billing,
    log: (line) => logs.push(line),
    now,
  });
  const run = async (authorization: string | null = `Bearer ${secret}`, method = 'POST') => {
    const headers: Record<string, string> = authorization === null ? {} : { authorization };
    const response = await handler(new Request(url, { method, headers }));
    return { status: response.status, body: await response.json() };
  };
  const assertNoPersonalData = () => {
    for (const line of logs) assert(!line.includes('601') && !line.includes(body), line);
  };
  return { queue, messages, delivered, logs, run, assertNoPersonalData };
}

const result = (sent: number, failed: number, released = 0, stopped = false) => ({
  status: 200,
  body: { sent, failed, released, stopped },
});

const serverError = { status: 500, body: { error: 'server_error' } };

Deno.test('S90: a message id is stored, with the reminder id as the reference', async () => {
  const { queue, messages, delivered, run } = setUp({ queue: new FakeQueue(1) });

  assertEquals(await run(), result(1, 0));

  assertEquals(queue.settled, 1);
  assertEquals(messages, [{ to: phone, body, from: null, reference: 'id-1' }]);
  assertEquals(queue.finished, [['id-1', delivered.sent[0].providerMessageId, null]]);
});

Deno.test('S158: every claim gets the billing switch', async () => {
  for (const billing of [true, false]) {
    const { queue, run } = setUp({ queue: new FakeQueue(2), billing });

    await run();

    // Two rows and the claim that finds none.
    assertEquals(queue.billing, [billing, billing, billing]);
  }
});

Deno.test('S83: two runs over one store send each message once', async () => {
  const { delivered, run } = setUp({ queue: new FakeQueue(10) });

  const [first, second] = await Promise.all([run(), run()]);

  assertEquals(first.body.sent + second.body.sent, 10);
  assertEquals(
    delivered.sent.map((sms) => sms.reference).sort(),
    Array.from({ length: 10 }, (_, i) => `id-${i + 1}`).sort(),
  );
});

Deno.test('S90: already sent counts as sent and the row is left as claimed', async () => {
  const { queue, run } = setUp({ queue: new FakeQueue(1), fail: alreadySent });

  assertEquals(await run(), result(1, 0));
  assertEquals(queue.finished, []);
  assertEquals(queue.released, []);
});

Deno.test('S90: a final error fails the row with its text', async () => {
  const { queue, run } = setUp({ queue: new FakeQueue(1), fail: final });

  assertEquals(await run(), result(0, 1));
  assertEquals(queue.finished, [['id-1', null, final().message]]);
});

Deno.test('S90: a retryable error releases the row after the loop', async () => {
  const { queue, messages, run } = setUp({ fail: (n) => n === 1 ? retryable() : undefined });

  assertEquals(await run(), result(2, 0, 1));
  // Released during the loop, it would have been claimed and sent again.
  assertEquals(messages.length, 3);
  assertEquals(queue.released, ['id-1']);
});

Deno.test('S90: an unknown error ends the run with 500, its row stays sent, the earlier retryable is released', async () => {
  const { queue, messages, run } = setUp({ fail: (n) => n === 1 ? retryable() : n === 2 ? unknown() : undefined });

  assertEquals(await run(), serverError);
  assertEquals(messages.length, 2);
  assertEquals(queue.released, ['id-1']);
  assertEquals(queue.finished, []);
});

Deno.test('S90: three retryable errors in a row stop the run and release all three', async () => {
  const { queue, messages, run } = setUp({ queue: new FakeQueue(5), fail: retryable });

  assertEquals(await run(), result(0, 0, 3, true));
  assertEquals(messages.length, 3);
  assertEquals(queue.released, ['id-1', 'id-2', 'id-3']);
});

Deno.test('S90: a sent, an already sent and a final error each start the count again', async () => {
  for (const [between, sent, failed] of [[undefined, 1, 0], [alreadySent, 1, 0], [final, 0, 1]] as const) {
    const { run } = setUp({ queue: new FakeQueue(5), fail: (n) => n === 3 ? between?.() : retryable() });

    assertEquals(await run(), result(sent, failed, 4));
  }
});

Deno.test('S90: a run claims at most 200, which is not stopping', async () => {
  const { queue, run } = setUp({ queue: new FakeQueue(201) });

  assertEquals(await run(), result(200, 0));
  assertEquals(queue.claims, 200);
});

Deno.test('S90: nothing is claimed after 100 seconds', async () => {
  let elapsed = 0;
  const { queue, run } = setUp({
    queue: new FakeQueue(5),
    // Each send takes 50 seconds.
    fail: () => {
      elapsed += 50_000;
      return undefined;
    },
    now: () => elapsed,
  });

  assertEquals(await run(), result(2, 0, 0, true));
  assertEquals(queue.claims, 2);
});

Deno.test('a database error is a 500', async () => {
  for (const step of ['settle', 'claim', 'finish'] as const) {
    const { queue, logs, run } = setUp({ queue: new FakeQueue(3, step) });

    assertEquals(await run(), serverError, step);
    assert(logs.some((line) => line.includes(`${step}_due_sms: boom`)), step);
    assertEquals(queue.released, [], step);
  }
});

Deno.test('a failed finish still releases the earlier retryable rows, not its own', async () => {
  const { queue, run } = setUp({
    queue: new FakeQueue(3, 'finish'),
    fail: (n) => n === 1 ? retryable() : undefined,
  });

  assertEquals(await run(), serverError);
  assertEquals(queue.released, ['id-1']);
});

Deno.test('a failed release is a 500', async () => {
  const { run } = setUp({ queue: new FakeQueue(1, 'release'), fail: retryable });

  assertEquals(await run(), serverError);
});

Deno.test('S91: only POST with the bearer secret does anything', async () => {
  const { queue, run } = setUp();

  assertEquals(await run(`Bearer ${secret}`, 'GET'), { status: 405, body: { error: 'method_not_allowed' } });
  for (const authorization of [null, 'Bearer wrong', secret]) {
    assertEquals(await run(authorization), { status: 401, body: { error: 'unauthorized' } });
  }
  assertEquals(queue.settled, 0);
});

Deno.test('S91: no log line holds a number, a text or what the gateway said', async () => {
  const errors = [undefined, alreadySent, final, retryable, unknown];
  const { logs, run, assertNoPersonalData } = setUp({ queue: new FakeQueue(5), fail: (n) => errors[n - 1]?.() });

  await run();

  assert(logs.length >= errors.length);
  assertNoPersonalData();
});

const oneNumber = () => new SmsGatewayError(`too many to ${phone}`, true, false, true);

Deno.test('S425: a refusal about one number releases the reminder and does not end the run', async () => {
  const queue = new FakeQueue(5);
  const { run } = setUp({ queue, fail: (n) => (n <= 4 ? oneNumber() : undefined) });

  assertEquals(await run(), result(1, 0, 4));
  assertEquals(queue.released, ['id-1', 'id-2', 'id-3', 'id-4']);
});

Deno.test('S425: three other retryable errors still end the run, with one about a number between them', async () => {
  const queue = new FakeQueue(6);
  const { run } = setUp({ queue, fail: (n) => (n === 2 ? oneNumber() : retryable()) });

  assertEquals(await run(), result(0, 0, 4, true));
});
