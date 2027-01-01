import { assertEquals, assertInstanceOf, assertRejects } from 'jsr:@std/assert@1';
import { BrevoEmailGateway, brevoEndpoint } from './brevo_email_gateway.ts';
import { EmailGatewayError, type EmailMessage } from './email_gateway.ts';
import { type DeliveredEmail, emailGatewayContract } from './email_gateway_contract.ts';

/** Records requests and answers like Brevo does. */
function fakeBrevo(reply: () => Response = () => Response.json({ messageId: '<1@smtp-relay>' }, { status: 201 })) {
  const requests: Request[] = [];
  const fetchFn: typeof fetch = (input, init) => {
    requests.push(new Request(input, init));
    return Promise.resolve(reply());
  };
  return { requests, fetchFn };
}

emailGatewayContract('BrevoEmailGateway', () => {
  const brevo = fakeBrevo();
  const bodies: DeliveredEmail[] = [];
  const gateway = new BrevoEmailGateway('key', (input, init) => {
    const payload = JSON.parse(String(init?.body));
    bodies.push({
      from: payload.sender,
      to: payload.to[0],
      subject: payload.subject,
      text: payload.textContent,
      html: payload.htmlContent,
      replyTo: payload.replyTo,
      headers: payload.headers ?? {},
    });
    return brevo.fetchFn(input, init);
  });
  return { gateway, lastDelivered: () => bodies.at(-1)! };
});

const message: EmailMessage = {
  from: { email: 'lista@example.com' },
  to: { email: 'jan@example.com' },
  subject: 'S',
  text: 'T',
  html: '<p>T</p>',
};

Deno.test('BrevoEmailGateway posts JSON to the transactional endpoint with the api-key header', async () => {
  const brevo = fakeBrevo();
  await new BrevoEmailGateway('secret-key', brevo.fetchFn).send(message);

  const request = brevo.requests[0];
  assertEquals(request.url, brevoEndpoint);
  assertEquals(request.method, 'POST');
  assertEquals(request.headers.get('api-key'), 'secret-key');
  assertEquals(request.headers.get('content-type'), 'application/json');
});

Deno.test('BrevoEmailGateway sends no headers field for a mail without an unsubscribe URL', async () => {
  const brevo = fakeBrevo();
  await new BrevoEmailGateway('k', brevo.fetchFn).send(message);

  assertEquals('headers' in await brevo.requests[0].json(), false);
});

Deno.test('BrevoEmailGateway: a 400 is a permanent failure', async () => {
  const brevo = fakeBrevo(() => Response.json({ code: 'invalid_parameter', message: 'bad email' }, { status: 400 }));
  const error = await assertRejects(
    () => new BrevoEmailGateway('k', brevo.fetchFn).send(message),
    EmailGatewayError,
    'bad email',
  );
  assertEquals(error.retryable, false);
  assertEquals(error.maybeSent, false);
});

Deno.test('BrevoEmailGateway: 429 and 5xx can be retried', async () => {
  for (const status of [429, 503]) {
    const brevo = fakeBrevo(() => new Response('', { status }));
    const error = await assertRejects(
      () => new BrevoEmailGateway('k', brevo.fetchFn).send(message),
      EmailGatewayError,
    );
    assertEquals(error.retryable, true, `status ${status}`);
  }
});

Deno.test('BrevoEmailGateway: a network error can be retried', async () => {
  const error = await assertRejects(
    () => new BrevoEmailGateway('k', () => Promise.reject(new TypeError('offline'))).send(message),
    EmailGatewayError,
  );
  assertEquals(error.retryable, true);
});

Deno.test('BrevoEmailGateway: a 2xx without a messageId may have been sent', async () => {
  for (const reply of [() => Response.json({}, { status: 201 }), () => new Response('<html>', { status: 200 })]) {
    const error = await assertRejects(
      () => new BrevoEmailGateway('k', fakeBrevo(reply).fetchFn).send(message),
      EmailGatewayError,
    );
    assertEquals([error.retryable, error.maybeSent], [false, true]);
  }
});

Deno.test('BrevoEmailGateway sends with a timeout, and a timeout is final, since the mail may have gone out', async () => {
  let signal: AbortSignal | null | undefined;
  const timedOut: typeof fetch = (_input, init) => {
    signal = init?.signal;
    return Promise.reject(new DOMException('Signal timed out.', 'TimeoutError'));
  };
  const timeout = AbortSignal.timeout;
  const asked: number[] = [];
  AbortSignal.timeout = (ms) => {
    asked.push(ms);
    return new AbortController().signal;
  };
  let error: EmailGatewayError;
  try {
    error = await assertRejects(
      () => new BrevoEmailGateway('k', timedOut).send(message),
      EmailGatewayError,
      'may have been sent',
    );
  } finally {
    AbortSignal.timeout = timeout;
  }
  assertEquals(asked, [10_000]);
  assertInstanceOf(signal, AbortSignal);
  assertEquals([error.retryable, error.maybeSent], [false, true]);
});

Deno.test("S429: a refusal carries the status and Brevo's error code, never its text", async () => {
  const cases: [BodyInit, string][] = [
    [JSON.stringify({ code: 'invalid_parameter', message: 'jan@example.com' }), '400 invalid_parameter'],
    [JSON.stringify({ code: 'jan@example.com', message: 'bad' }), '400'],
    [JSON.stringify({ code: 7 }), '400'],
    ['<html>jan@example.com</html>', '400'],
  ];

  for (const [body, status] of cases) {
    const brevo = fakeBrevo(() => new Response(body, { status: 400, statusText: 'jan@example.com' }));
    const error = await assertRejects(
      () => new BrevoEmailGateway('k', brevo.fetchFn).send(message),
      EmailGatewayError,
    );
    assertEquals(error.vendorStatus, status);
  }
});

Deno.test('S428: BrevoEmailGateway does not follow a redirect, which is an ordinary gateway error', async () => {
  let redirect: RequestRedirect | undefined;
  // What fetch does with `redirect: 'error'` when the answer is a redirect.
  const redirected: typeof fetch = (_input, init) => {
    redirect = init?.redirect;
    return Promise.reject(new TypeError('Fetch failed: Encountered redirect while redirect mode is set to error'));
  };

  const error = await assertRejects(
    () => new BrevoEmailGateway('k', redirected).send(message),
    EmailGatewayError,
    'request failed',
  );

  assertEquals(redirect, 'error');
  assertEquals([error.retryable, error.maybeSent], [true, false]);
});
