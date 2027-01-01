import { assertEquals, assertInstanceOf, assertRejects, assertStringIncludes } from 'jsr:@std/assert@1';
import { SmsGatewayError, type SmsMessage } from './sms_gateway.ts';
import { type DeliveredSms, smsGatewayContract } from './sms_gateway_contract.ts';
import { smsapiEndpoint, SmsapiSmsGateway } from './smsapi_sms_gateway.ts';

const accepted = () =>
  Response.json({
    count: 1,
    list: [{ id: '1460969715572091219', points: 0.16, number: '48601234567', status: 'QUEUE', error: null, parts: 1 }],
  });

/** Records requests and answers like SMSAPI does. */
function fakeSmsapi(reply: () => Response = accepted) {
  const requests: Request[] = [];
  const fetchFn: typeof fetch = (input, init) => {
    requests.push(new Request(input, init));
    return Promise.resolve(reply());
  };
  return { requests, fetchFn };
}

smsGatewayContract('SmsapiSmsGateway', () => {
  const delivered: DeliveredSms[] = [];
  const indexes = new Set<string>();
  const gateway = new SmsapiSmsGateway('token', (input, init) => {
    const form = init?.body as URLSearchParams;
    // As SMSAPI does with check_idx: a repeated idx is error 53.
    const idx = form.get('idx');
    if (idx !== null && form.get('check_idx') === '1') {
      if (indexes.has(idx)) return Promise.resolve(Response.json({ error: 53, message: 'idx is not unique' }));
      indexes.add(idx);
    }
    delivered.push({
      to: `+${form.get('to')}`,
      body: form.get('message')!,
      from: form.get('from') ?? undefined,
      reference: idx ?? undefined,
    });
    return fakeSmsapi().fetchFn(input, init);
  });
  return { gateway, lastDelivered: () => delivered.at(-1)! };
});

const message: SmsMessage = { to: '+48601234567', body: 'Zbliża się termin.' };

Deno.test('SmsapiSmsGateway posts a form with the bearer token, JSON output and UTF-8', async () => {
  const smsapi = fakeSmsapi();
  const sent = await new SmsapiSmsGateway('secret-token', smsapi.fetchFn).send(message);

  const request = smsapi.requests[0];
  assertEquals(request.url, smsapiEndpoint);
  assertEquals(request.method, 'POST');
  assertEquals(request.headers.get('authorization'), 'Bearer secret-token');
  assertStringIncludes(request.headers.get('content-type')!, 'application/x-www-form-urlencoded');
  const form = new URLSearchParams(await request.text());
  assertEquals(form.get('to'), '48601234567');
  assertEquals(form.get('format'), 'json');
  assertEquals(form.get('encoding'), 'utf-8');
  assertEquals(sent.providerMessageId, '1460969715572091219');
});

Deno.test('SmsapiSmsGateway sends the reference as idx without hyphens, with check_idx, and neither without one', async () => {
  const smsapi = fakeSmsapi();
  const gateway = new SmsapiSmsGateway('t', smsapi.fetchFn);

  await gateway.send({ ...message, reference: '98000000-0000-4000-8000-000000000001' });
  await gateway.send(message);

  const [withReference, without] = await Promise.all(
    smsapi.requests.map(async (request) => new URLSearchParams(await request.text())),
  );
  assertEquals(withReference.get('idx'), '98000000000040008000000000000001');
  assertEquals(withReference.get('check_idx'), '1');
  assertEquals(without.has('idx'), false);
  assertEquals(without.has('check_idx'), false);
});

Deno.test('S148: notify_url is sent with a callback address and not without one', async () => {
  const smsapi = fakeSmsapi();
  const address = 'https://api.example.com/functions/v1/sms-webhook/fake-secret';

  await new SmsapiSmsGateway('t', smsapi.fetchFn, address).send(message);
  await new SmsapiSmsGateway('t', smsapi.fetchFn).send(message);

  const [withAddress, without] = await Promise.all(
    smsapi.requests.map(async (request) => new URLSearchParams(await request.text())),
  );
  assertEquals(withAddress.get('notify_url'), address);
  assertEquals(without.has('notify_url'), false);
});

Deno.test('SmsapiSmsGateway sends with a timeout, and a timeout is final, since the message may have gone out', async () => {
  let signal: AbortSignal | null | undefined;
  await new SmsapiSmsGateway('t', (input, init) => {
    signal = init?.signal;
    return fakeSmsapi().fetchFn(input, init);
  }).send(message);
  assertInstanceOf(signal, AbortSignal);

  const timedOut = () => Promise.reject(new DOMException('Signal timed out.', 'TimeoutError'));
  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', timedOut).send(message),
    SmsGatewayError,
    'may have been sent',
  );
  assertEquals(error.retryable, false);
});

Deno.test('SmsapiSmsGateway: an error in a 200 response is still an error, without the echoed number', async () => {
  const smsapi = fakeSmsapi(() =>
    Response.json({
      invalid_numbers: [{ number: '48601234567', submitted_number: '48601234567', message: 'Invalid phone number' }],
      error: 13,
      message: 'No correct phone numbers',
    })
  );
  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message),
    SmsGatewayError,
    'error 13 No correct phone numbers',
  );
  assertEquals(error.retryable, false);
  assertEquals(error.message.includes('601234567'), false);
});

Deno.test('SmsapiSmsGateway: a refusal of the message itself (length, number, sender) is permanent', async () => {
  for (const code of [11, 12, 13, 14]) {
    const smsapi = fakeSmsapi(() => Response.json({ error: code, message: 'refused' }));
    const error = await assertRejects(() => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message), SmsGatewayError);
    assertEquals(error.retryable, false, `code ${code}`);
  }
});

Deno.test('SmsapiSmsGateway: the account, passing limits, busy and internal errors can be retried', async () => {
  for (const code of [52, 70, 74, 96, 101, 102, 103, 105, 200, 201, 202, 203, 999]) {
    const smsapi = fakeSmsapi(() => Response.json({ error: code, message: 'later' }));
    const error = await assertRejects(() => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message), SmsGatewayError);
    assertEquals(error.retryable, true, `code ${code}`);
  }
});

Deno.test('SmsapiSmsGateway: a code sent as a numeric string is read the same way', async () => {
  const smsapi = fakeSmsapi(() => Response.json({ error: '202', message: 'Too many simultaneous requests' }));
  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message),
    SmsGatewayError,
    'error 202',
  );
  assertEquals(error.retryable, true);
});

Deno.test('SmsapiSmsGateway: an error on the list entry fails the send', async () => {
  const smsapi = fakeSmsapi(() =>
    Response.json({ count: 1, list: [{ id: '1460969715572091219', status: 'REJECTED', error: 13 }] })
  );
  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message),
    SmsGatewayError,
    'error 13',
  );
  assertEquals(error.retryable, false);
});

Deno.test("SmsapiSmsGateway: a number in SMSAPI's own text is masked", async () => {
  for (const number of ['+48601234567', '601 234 567', '601-234-567']) {
    const smsapi = fakeSmsapi(() => Response.json({ error: 57, message: `Number ${number} is on the blacklist` }));
    const error = await assertRejects(() => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message), SmsGatewayError);
    assertEquals(error.message, 'smsapi: error 57 Number <number> is on the blacklist', number);
  }
});

const statuses: [number, boolean][] = [[401, true], [403, true], [429, true], [503, true], [400, false], [404, false]];

Deno.test('SmsapiSmsGateway: 401, 403, 429 and 5xx without a JSON error can be retried, others cannot', async () => {
  for (const [status, retryable] of statuses) {
    const smsapi = fakeSmsapi(() => new Response('<html></html>', { status }));
    const error = await assertRejects(() => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message), SmsGatewayError);
    assertEquals(error.retryable, retryable, `status ${status}`);
  }
});

Deno.test('SmsapiSmsGateway: a network error can be retried', async () => {
  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', () => Promise.reject(new TypeError('offline'))).send(message),
    SmsGatewayError,
  );
  assertEquals(error.retryable, true);
});

Deno.test('SmsapiSmsGateway: a success without a readable id is a permanent failure, so it is never resent', async () => {
  // The second reply carries the id as a JSON number, which JSON.parse cannot hold exactly.
  for (const reply of ['{"count":0,"list":[]}', '{"count":1,"list":[{"id":1460969715572091219,"error":null}]}']) {
    const smsapi = fakeSmsapi(() => new Response(reply, { headers: { 'content-type': 'application/json' } }));
    const error = await assertRejects(
      () => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message),
      SmsGatewayError,
      'may have been sent',
    );
    assertEquals(error.retryable, false);
  }
});

Deno.test('S428: SmsapiSmsGateway does not follow a redirect, which is an ordinary gateway error', async () => {
  let redirect: RequestRedirect | undefined;
  // What fetch does with `redirect: 'error'` when the answer is a redirect.
  const redirected: typeof fetch = (_input, init) => {
    redirect = init?.redirect;
    return Promise.reject(new TypeError('Fetch failed: Encountered redirect while redirect mode is set to error'));
  };

  const error = await assertRejects(
    () => new SmsapiSmsGateway('t', redirected).send(message),
    SmsGatewayError,
    'request failed',
  );

  assertEquals(redirect, 'error');
  assertEquals([error.retryable, error.alreadySent, error.aboutThisNumber], [true, false, false]);
});

Deno.test('S425: only code 52 is about one number', async () => {
  for (const code of [52, 101, 103, 203, 999, 13]) {
    const smsapi = fakeSmsapi(() => Response.json({ error: code, message: 'no' }));
    const error = await assertRejects(() => new SmsapiSmsGateway('t', smsapi.fetchFn).send(message), SmsGatewayError);
    assertEquals(error.aboutThisNumber, code === 52, `code ${code}`);
  }
});
