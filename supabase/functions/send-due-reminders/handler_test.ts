import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1';
import type { DueReminder, NewReminder, ReminderStore } from '../_shared/reminders/reminder_store.ts';
import { createSendDueRemindersHandler } from './handler.ts';

const url = 'https://api.example.com/functions/v1/send-due-reminders';
const secret = 'test-jobs-secret';
const now = new Date('2026-12-15T10:00:00Z');

const reminder = (n: number): DueReminder => ({
  client_id: `client-${n}`,
  due_on: '2027-01-14',
  offset_days: 30,
  send_at: '2026-12-15T07:00:00+00:00',
  equipment_id: `equipment-${n}`,
  template: '{imie}, {usluga} {termin}. {telefon} {firma}',
  client_name: `Klient ${n}`,
  client_phone: `+4810000000${n}`,
  business_name: 'Firma Testowa',
  business_phone: '+48601234567',
  services: [{ name: 'Komin', template_key: null }],
});

/** Account `account-<n>` has one reminder; [failing] rejects with [error] in [failsIn]. */
class FakeStore implements ReminderStore {
  calls = 0;
  readonly asked: [string, Date][] = [];
  readonly created = new Map<string, NewReminder[]>();

  constructor(
    private readonly accounts = ['account-1', 'account-2', 'account-3'],
    private readonly failing?: string,
    private readonly failsIn: 'list' | 'read' | 'create' = 'read',
    private readonly error = new Error('due_reminders_to_create: time zone "x" not recognized'),
  ) {}

  dueReminderAccounts(): Promise<string[]> {
    this.calls++;
    return this.failsIn === 'list' ? Promise.reject(this.error) : Promise.resolve(this.accounts);
  }

  dueRemindersToCreate(userId: string, at: Date): Promise<DueReminder[]> {
    this.calls++;
    this.asked.push([userId, at]);
    if (userId === this.failing && this.failsIn === 'read') return Promise.reject(this.error);
    return Promise.resolve([reminder(Number(userId.at(-1)))]);
  }

  createDueReminders(userId: string, reminders: NewReminder[]): Promise<number> {
    this.calls++;
    if (userId === this.failing && this.failsIn === 'create') return Promise.reject(this.error);
    this.created.set(userId, reminders);
    return Promise.resolve(reminders.length);
  }
}

function setUp(store = new FakeStore()) {
  const logs: string[] = [];
  const handler = createSendDueRemindersHandler({ store, secret, log: (line) => logs.push(line), now: () => now });
  const run = async (authorization: string | null = `Bearer ${secret}`, method = 'POST') => {
    const headers: Record<string, string> = authorization === null ? {} : { authorization };
    const response = await handler(new Request(url, { method, headers }));
    return { status: response.status, body: await response.json() };
  };
  return { store, logs, run };
}

Deno.test('each account gets its own rows, rendered, with one time for the run', async () => {
  const { store, run } = setUp();

  assertEquals(await run(), { status: 200, body: { created: 3, failed: 0 } });

  assertEquals(store.asked, [['account-1', now], ['account-2', now], ['account-3', now]]);
  assertEquals(store.created.get('account-2'), [{
    client_id: 'client-2',
    due_on: '2027-01-14',
    offset_days: 30,
    send_at: '2026-12-15T07:00:00+00:00',
    equipment_id: 'equipment-2',
    phone: '+48100000002',
    body: 'Klient 2, Komin 14.01.2027. 601 234 567 Firma Testowa',
  }]);
});

Deno.test('S79: another method is refused and touches no data', async () => {
  const { store, run } = setUp();

  assertEquals(await run(`Bearer ${secret}`, 'GET'), { status: 405, body: { error: 'method_not_allowed' } });
  assertEquals(store.calls, 0);
});

Deno.test('S79: without the secret or with a wrong one it is refused and touches no data', async () => {
  const { store, run } = setUp();

  for (const authorization of [null, 'Bearer wrong', `Bearer ${secret}x`, secret, 'Bearer']) {
    assertEquals(await run(authorization), { status: 401, body: { error: 'unauthorized' } });
  }
  assertEquals(store.calls, 0);
});

Deno.test('S79: one failing account of three leaves the other two their rows', async () => {
  for (const failsIn of ['read', 'create'] as const) {
    const { store, logs, run } = setUp(new FakeStore(undefined, 'account-2', failsIn));

    assertEquals(await run(), { status: 200, body: { created: 2, failed: 1 } });
    assertEquals([...store.created.keys()], ['account-1', 'account-3']);
    assertStringIncludes(logs[0], 'account account-2 failed: due_reminders_to_create');
  }
});

Deno.test('S79: a failed account list is a 500', async () => {
  const { logs, run } = setUp(new FakeStore(undefined, undefined, 'list', new Error('connection refused')));

  assertEquals(await run(), { status: 500, body: { error: 'server_error' } });
  assertStringIncludes(logs[0], 'connection refused');
});

Deno.test('the logs never hold a name, a phone, a text or the secret', async () => {
  const scenarios = [setUp(), setUp(new FakeStore(undefined, 'account-2', 'create'))];
  for (const { run } of scenarios) await run();

  const logs = scenarios.flatMap((scenario) => scenario.logs).join('\n');
  assertStringIncludes(logs, 'account-2');
  for (const private_ of ['Klient', '+48', '601 234', 'Firma', 'Komin', secret]) {
    assert(!logs.includes(private_), `the logs hold "${private_}"`);
  }
});
