import { assert, assertEquals, assertInstanceOf, assertRejects } from 'jsr:@std/assert@1';
import { userId } from '../_shared/auth_testing.ts';
import { createAnalyticsEraser } from './posthog.ts';

const key = 'test-key';
const marker = 'answer-marker';
const complete = { POSTHOG_PERSONAL_API_KEY: ` ${key} `, POSTHOG_PROJECT_ID: ' 123 ' };

function setUp(settings: Record<string, string>, fetchFn?: typeof fetch) {
  const logs: string[] = [];
  const erase = createAnalyticsEraser((name) => settings[name], (line) => logs.push(line), fetchFn);
  return { erase, logs };
}

Deno.test('the request has the EU address, the key and the body, and 202 succeeds with or without a person', async () => {
  for (const persons of [0, 1]) {
    const calls: [string, RequestInit | undefined][] = [];
    const { erase, logs } = setUp(complete, (input, init) => {
      calls.push([String(input), init]);
      return Promise.resolve(Response.json({ persons_found: persons, deletion_errors: [] }, { status: 202 }));
    });

    await erase!(userId);

    assertEquals(calls.length, 1);
    const [url, init] = calls[0];
    assertEquals(url, 'https://eu.posthog.com/api/projects/123/persons/bulk_delete/');
    assertEquals(init?.method, 'POST');
    assertEquals(new Headers(init?.headers).get('authorization'), `Bearer ${key}`);
    assertEquals(new Headers(init?.headers).get('content-type'), 'application/json');
    assertEquals(JSON.parse(String(init?.body)), { distinct_ids: [userId], delete_events: true });
    assertEquals(init?.redirect, 'error');
    assertInstanceOf(init?.signal, AbortSignal);
    assertEquals(logs, []);
  }
});

Deno.test('the request gives up after 10 seconds', async () => {
  const timeout = AbortSignal.timeout;
  const limit = new AbortController().signal;
  const asked: number[] = [];
  let signal: AbortSignal | null | undefined;
  AbortSignal.timeout = (ms) => {
    asked.push(ms);
    return limit;
  };
  try {
    await setUp(complete, (_input, init) => {
      signal = init?.signal;
      return Promise.resolve(Response.json({}, { status: 202 }));
    }).erase!(userId);
  } finally {
    AbortSignal.timeout = timeout;
  }

  assertEquals(asked, [10_000]);
  assert(signal === limit);
});

Deno.test('every other answer throws, without the key or the answer in the message', async () => {
  const text = `${marker} ${key}`;
  const answer = (status: number, body: string) => () =>
    Promise.resolve(new Response(body, { status, statusText: text }));
  const failures: typeof fetch[] = [
    answer(200, '{}'),
    answer(401, text),
    answer(429, text),
    answer(503, text),
    // Dropping the unread body fails with the stream's own error.
    () =>
      Promise.resolve(new Response(new ReadableStream({ start: (c) => c.error(new Error(text)) }), { status: 503 })),
    () => Promise.reject(new TypeError(text)),
    () => Promise.reject(new DOMException(text, 'TimeoutError')),
    answer(202, JSON.stringify({ deletion_errors: [{ person: text }] })),
    answer(202, JSON.stringify({ deletion_errors: text })),
    answer(202, text),
    answer(202, 'null'),
    answer(202, '[]'),
  ];

  for (const [index, fetchFn] of failures.entries()) {
    const error = await assertRejects(() => setUp(complete, fetchFn).erase!(userId), Error, 'posthog:');
    assert(!error.message.includes(key), `case ${index}`);
    assert(!error.message.includes(marker), `case ${index}`);
    assertEquals(error.cause, undefined, `case ${index}`);
  }
});

Deno.test('both settings empty give no eraser and no log line', () => {
  for (const settings of [{}, { POSTHOG_PERSONAL_API_KEY: ' ', POSTHOG_PROJECT_ID: '' }] as Record<string, string>[]) {
    const { erase, logs } = setUp(settings);
    assertEquals(erase, null);
    assertEquals(logs, []);
  }
});

Deno.test('one setting alone gives no eraser and one log line naming the missing one', () => {
  const cases: [Record<string, string>, string][] = [
    [{ POSTHOG_PERSONAL_API_KEY: key }, 'POSTHOG_PROJECT_ID'],
    [{ POSTHOG_PROJECT_ID: '123' }, 'POSTHOG_PERSONAL_API_KEY'],
  ];

  for (const [settings, missing] of cases) {
    const { erase, logs } = setUp(settings);
    assertEquals(erase, null);
    assertEquals(logs, [`delete-account: no PostHog delete: ${missing} is not set`]);
  }
});
