import { assertEquals } from 'jsr:@std/assert@1';
import { unzipSync } from 'npm:fflate@0.8.2';
import { fakeGetClaims, now, post, userClaims } from '../_shared/auth_testing.ts';
import { createExportHandler, type Pull, type Row, toCsv } from './handler.ts';

const url = 'https://api.example.com/functions/v1/export-account';
const jan = '10000000-0000-4000-8000-000000000001';
const anna = '10000000-0000-4000-8000-000000000002';

/** Two clients, each with a row in every table that names a client. */
const pulled: Pull = {
  changes: {
    profiles: [{
      user_id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      owner_name: 'Jan Nowak',
      reminder_offsets_days: [30, 7],
    }],
    trades: [{ id: 't1', name: null, template_key: 'chimney' }],
    service_types: [{ id: 's1', trade_id: 't1', cycle_months: 12 }],
    clients: [
      { id: jan, name: 'Jan Kowalski', phone: '+48601234567', note: 'Brama, "od podwórka"\ndzwonić', lat: 52.2 },
      { id: anna, name: 'Anna Nowak', phone: null, note: null, lat: null, deleted_at: '2026-12-01T10:00:00+00:00' },
    ],
    equipment: [{ id: 'e1', client_id: jan }, { id: 'e2', client_id: anna }],
    appointments: [{ id: 'a1', client_id: jan }, { id: 'a2', client_id: anna }],
    visits: [{ id: 'v1', client_id: jan }, { id: 'v2', client_id: anna }],
    visit_items: [{ id: 'i1', visit_id: 'v1', equipment_id: 'e1' }, { id: 'i2', visit_id: 'v2', equipment_id: 'e2' }],
    devices: [{ id: 'd1', platform: 'android' }],
    reminders: [{ id: 'r1', client_id: jan }, { id: 'r2', client_id: anna }],
  },
};

function setUp(
  pull: () => Promise<{ data: Pull | null; error: { message: string } | null }> = () =>
    Promise.resolve({ data: pulled, error: null }),
) {
  const pulls: string[] = [];
  const logs: string[] = [];
  const handler = createExportHandler({
    getClaims: fakeGetClaims({ good: userClaims(3600) }),
    pull: (token) => {
      pulls.push(token);
      return pull();
    },
    now: () => now,
    log: (line) => logs.push(line),
  });
  return { handler, pulls, logs };
}

async function unzip(response: Response): Promise<Record<string, string>> {
  const files = unzipSync(new Uint8Array(await response.arrayBuffer()));
  // ignoreBOM keeps the CSV's byte-order mark, which a plain decode drops.
  const utf8 = new TextDecoder('utf-8', { ignoreBOM: true });
  return Object.fromEntries(Object.entries(files).map(([name, bytes]) => [name, utf8.decode(bytes)]));
}

Deno.test('the whole account: one JSON and one CSV per table, as the pull returned it', async () => {
  const { handler, pulls } = setUp();

  const response = await handler(post(url, 'good'));

  assertEquals(response.status, 200);
  assertEquals(response.headers.get('content-type'), 'application/octet-stream');
  assertEquals(response.headers.get('content-disposition'), 'attachment; filename="rewizyta-2026-12-03.zip"');
  assertEquals(pulls, ['good']);
  const files = await unzip(response);
  assertEquals(Object.keys(files).sort(), Object.keys(pulled.changes).flatMap((t) => [`${t}.csv`, `${t}.json`]).sort());
  for (const [table, rows] of Object.entries(pulled.changes)) {
    assertEquals(JSON.parse(files[`${table}.json`]), rows, table);
    assertEquals(files[`${table}.csv`], toCsv(rows), table);
  }
});

Deno.test('an empty JSON object is the whole account too, and a re-authentication is not needed', async () => {
  const { handler } = setUp();

  const files = await unzip(await handler(post(url, 'good', {})));

  assertEquals(JSON.parse(files['clients.json']).length, 2);
});

Deno.test('one client: that client and their rows, visit items through their visits', async () => {
  const { handler } = setUp();

  const files = await unzip(await handler(post(url, 'good', { client_id: jan.toUpperCase() })));

  assertEquals(Object.keys(files).sort(), [
    'appointments.csv',
    'appointments.json',
    'clients.csv',
    'clients.json',
    'equipment.csv',
    'equipment.json',
    'reminders.csv',
    'reminders.json',
    'visit_items.csv',
    'visit_items.json',
    'visits.csv',
    'visits.json',
  ]);
  const ids = (table: string) => JSON.parse(files[`${table}.json`]).map((row: Row) => row.id);
  assertEquals(ids('clients'), [jan]);
  assertEquals(ids('equipment'), ['e1']);
  assertEquals(ids('appointments'), ['a1']);
  assertEquals(ids('visits'), ['v1']);
  assertEquals(ids('visit_items'), ['i1']);
  assertEquals(ids('reminders'), ['r1']);
});

Deno.test('a soft-deleted client can be exported', async () => {
  const { handler } = setUp();

  const files = await unzip(await handler(post(url, 'good', { client_id: anna })));

  assertEquals(JSON.parse(files['clients.json'])[0].id, anna);
});

Deno.test("a client that is not the caller's is a 404, not an empty ZIP", async () => {
  const { handler } = setUp();

  const response = await handler(post(url, 'good', { client_id: '10000000-0000-4000-8000-000000000009' }));

  assertEquals(response.status, 404);
  assertEquals(await response.json(), { error: 'not_found' });
});

Deno.test('a malformed client id or body is refused before any pull', async () => {
  const { handler, pulls } = setUp();
  const notJson = new Request(url, {
    method: 'POST',
    headers: { authorization: 'Bearer good', 'content-type': 'text/plain' },
    body: `{"client_id":"${jan}"}`,
  });

  for (const request of [post(url, 'good', { client_id: 'jan' }), post(url, 'good', { client_id: 42 }), notJson]) {
    const response = await handler(request);
    assertEquals(response.status, 400);
    assertEquals(await response.json(), { error: 'invalid_request' });
  }
  assertEquals(pulls, []);
});

Deno.test('no token, or an invalid one, is a 401 and pulls nothing', async () => {
  const { handler, pulls } = setUp();

  for (const token of [null, 'forged']) {
    const response = await handler(post(url, token));
    assertEquals(response.status, 401);
    assertEquals(await response.json(), { error: 'unauthorized' });
  }
  assertEquals(pulls, []);
});

Deno.test('only POST', async () => {
  const { handler } = setUp();
  assertEquals((await handler(new Request(url, { headers: { authorization: 'Bearer good' } }))).status, 405);
});

Deno.test('a failed pull is a 500 and is logged', async () => {
  const { handler, logs } = setUp(() => Promise.resolve({ data: null, error: { message: 'timeout' } }));

  const response = await handler(post(url, 'good'));

  assertEquals(response.status, 500);
  assertEquals(await response.json(), { error: 'server_error' });
  assertEquals(logs, ['export-account: sync_pull: timeout']);
});

Deno.test('CSV: a header from the first row, RFC 4180 quoting, null empty, lists as JSON, a BOM', () => {
  assertEquals(
    toCsv([
      { id: 1, name: 'Jan "Janek" Kowalski', note: 'a,b\r\nc', phone: '+48601234567', offsets: [30, 7], gone: null },
      { id: 2, name: 'Zażółć', note: '', phone: null, offsets: [], gone: true },
    ]),
    '\uFEFFid,name,note,phone,offsets,gone\r\n' +
      '1,"Jan ""Janek"" Kowalski","a,b\r\nc",+48601234567,"[30,7]",\r\n' +
      '2,Zażółć,,,[],true\r\n',
  );
});

Deno.test('CSV: an empty table is an empty file', () => {
  assertEquals(toCsv([]), '');
});
