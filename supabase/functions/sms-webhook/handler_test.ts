import { assert, assertEquals } from 'jsr:@std/assert@1';
import type { SmsDeliveryStore } from '../_shared/reminders/reminder_store.ts';
import { createSmsWebhookHandler } from './handler.ts';

const base = 'https://api.example.com/functions/v1/sms-webhook';
const secret = 'fake-webhook-secret';
const number = '48601234567';

const idx = (n: number) => `9800000000004000800000000000000${n}`;
const id = (n: number) => `98000000-0000-4000-8000-00000000000${n}`;

type Call = [string, string | null, string | null];

/** Runs one request against a fresh handler and checks every console line it wrote. */
async function call(
  query: Record<string, string>,
  { path = `/${secret}`, method = 'GET', failsFor, unknown = false }: {
    path?: string;
    method?: string;
    failsFor?: string;
    /** The store finds no row. */
    unknown?: boolean;
  } = {},
) {
  const calls: Call[] = [];
  const store: SmsDeliveryStore = {
    recordSmsDelivery: (reminder, providerMessageId, error) => {
      calls.push([reminder, providerMessageId, error]);
      return reminder === failsFor ? Promise.reject(new Error('record_sms_delivery: boom')) : Promise.resolve(!unknown);
    },
  };
  const logs: string[] = [];
  const { log, warn, error } = console;
  console.log = console.warn = console.error = (...args: unknown[]) => void logs.push(args.join(' '));
  let status: number;
  let body: string;
  let type: string | null;
  try {
    // As SMSAPI calls: the number is always among the parameters.
    const url = `${base}${path}?${new URLSearchParams({ ...query, to: number })}`;
    const response = await createSmsWebhookHandler({ store, secret })(new Request(url, { method }));
    status = response.status;
    type = response.headers.get('content-type');
    body = await response.text();
  } finally {
    Object.assign(console, { log, warn, error });
  }
  for (const line of logs) assert(!line.includes(secret) && !line.includes('601234567'), line);
  return { status, body, type, calls, logs };
}

const report = (n: number, status = '404') => ({ MsgId: `msg-${n}`, status, idx: idx(n) });

Deno.test('S146: every row of the status table', async () => {
  const rows: [string, string | null][] = [
    ['404', null],
    ['402', 'smsapi: 402 EXPIRED'],
    ['405', 'smsapi: 405 UNDELIVERED'],
    ['406', 'smsapi: 406 FAILED'],
    ['407', 'smsapi: 407 REJECTED'],
  ];
  for (const [status, error] of rows) {
    const result = await call(report(1, status));
    assertEquals([result.status, result.body, result.type], [200, 'OK', 'text/plain'], status);
    assertEquals(result.calls, [[id(1), 'msg-1', error]], status);
  }
  for (const status of ['401', '403', '408', '409', '410', '411', '412', '999', '', '404.0', 'toString']) {
    const result = await call(report(1, status));
    assertEquals([result.status, result.body, result.calls], [200, 'OK', []], status);
  }
});

Deno.test('S146: every row of the answer table', async () => {
  assertEquals((await call(report(1), { method: 'POST' })).body, '{"error":"method_not_allowed"}');
  assertEquals((await call(report(1), { path: '/wrong' })).body, '{"error":"unauthorized"}');
  const broken = await call(report(1), { failsFor: id(1) });
  assertEquals([broken.status, broken.body], [500, '{"error":"server_error"}']);
  const unknown = await call(report(1), { unknown: true });
  assertEquals([unknown.status, unknown.body], [200, 'OK']);
  assertEquals(unknown.logs, ['sms-webhook: changed 0, failed 0']);
  const empty = await call({});
  assertEquals([empty.status, empty.body, empty.calls], [200, 'OK', []]);
});

Deno.test('S146: one call carries five reports, and a sixth is ignored', async () => {
  const numbers = [1, 2, 3, 4, 5, 6];
  const result = await call({
    MsgId: numbers.map((n) => `msg-${n}`).join(','),
    status: '404,405,408,404,407,404',
    idx: numbers.map(idx).join(','),
  });

  assertEquals(result.status, 200);
  assertEquals(result.calls, [
    [id(1), 'msg-1', null],
    [id(2), 'msg-2', 'smsapi: 405 UNDELIVERED'],
    [id(4), 'msg-4', null],
    [id(5), 'msg-5', 'smsapi: 407 REJECTED'],
  ]);
});

Deno.test('S146: an empty and a malformed idx are skipped without shifting the others', async () => {
  const result = await call({
    MsgId: 'a,b,c,d',
    status: '404,402,402,406',
    idx: `${idx(1)},,not-an-id,${idx(4)}`,
  });

  assertEquals(result.calls, [[id(1), 'a', null], [id(4), 'd', 'smsapi: 406 FAILED']]);
});

Deno.test('a missing or empty message id reaches the store as null', async () => {
  assertEquals((await call({ status: '404', idx: idx(1) })).calls, [[id(1), null, null]]);
  assertEquals((await call({ ...report(1), MsgId: '' })).calls, [[id(1), null, null]]);
});

Deno.test('S146: a failing report does not stop the others, and the call answers 500', async () => {
  const result = await call(
    { MsgId: 'a,b,c', status: '404,404,404', idx: [1, 2, 3].map(idx).join(',') },
    { failsFor: id(2) },
  );

  assertEquals(result.status, 500);
  assertEquals(result.calls.map(([reminder]) => reminder), [id(1), id(2), id(3)]);
  assertEquals(result.logs, [
    `sms-webhook: report 404 of ${id(2)} failed: record_sms_delivery: boom`,
    'sms-webhook: changed 2, failed 1',
  ]);
});

Deno.test('S147: without the secret, with a wrong one or with a POST the store is never called', async () => {
  for (const path of ['', '/', '/wrong', `/${secret}/`, `/${secret}x`]) {
    const result = await call(report(1), { path });
    assertEquals([result.status, result.calls], [401, []], path);
  }
  const posted = await call(report(1), { method: 'POST' });
  assertEquals([posted.status, posted.calls], [405, []]);
});
