/**
 * One row per edge function, and the rules every function keeps: what it
 * refuses, and that it refuses before it does anything. A folder without a row
 * fails the first test (supabase/README.md, "Adding an edge function").
 */
import { assert, assertEquals, assertRejects } from 'jsr:@std/assert@1';
import { createDeleteHandler } from '../delete-account/handler.ts';
import { createExportHandler } from '../export-account/handler.ts';
import { createRedeemHandler } from '../redeem-promo/handler.ts';
import { createSendDueRemindersHandler } from '../send-due-reminders/handler.ts';
import { createSendPendingSmsHandler } from '../send-pending-sms/handler.ts';
import { createSmsWebhookHandler } from '../sms-webhook/handler.ts';
import { createConfirmHandler } from '../waitlist-confirm/handler.ts';
import { createLaunchMailHandler } from '../waitlist-launch-mail/handler.ts';
import { createSignupHandler } from '../waitlist-signup/handler.ts';
import { createUnsubscribeHandler } from '../waitlist-unsubscribe/handler.ts';
import { fakeGetClaims, now, userClaims } from './auth_testing.ts';
import { confirmToken, testConfig } from './waitlist/testing.ts';

/** Who may call: a signed-in user, the bearer secret, the secret in the path, the website, or also a mail client. */
type Caller = 'user' | 'bearer secret' | 'path secret' | 'website' | 'website or mail client';

interface Rule {
  methods: string[];
  caller: Caller;
  verifyJwt: boolean;
  handler: (fakes: Fakes) => (request: Request) => Promise<Response>;
  /** A body the function accepts, and each field with values it refuses. Left out when it reads no body. */
  body?: { valid: Record<string, unknown>; refused: Record<string, unknown[]> };
  /** The name of the secret the function does not start without. */
  secretName?: string;
  /** S411 is proved in the function's own test file, named in the row's comment. */
  callerProvedInOwnTest?: true;
}

interface Fakes {
  /** Stands for the store and the gateway: every call is counted and fails. */
  // deno-lint-ignore no-explicit-any
  outside: any;
  log: (line: string) => void;
}

const secret = 'canary-secret';
const userToken = 'canary-user-token';
const anonToken = 'canary-anon-token';
const wrong = 'canary-wrong-credential';
const email = 'canary@example.com';
const phone = '+48601234567';
const code = 'REWI-7K3M-9QZT';
const id = '98000000-0000-4000-8000-000000000001';
const databaseText = 'canary database error';
/** What no answer and no log line of a refusal or a 500 may hold. */
const inputs = [secret, userToken, anonToken, wrong, email, phone.slice(3), code, '7k3m', confirmToken, 'canary-input'];

const getClaims = fakeGetClaims({ [userToken]: userClaims(), [anonToken]: { role: 'anon' } });

const functions: Record<string, Rule> = {
  'delete-account': {
    methods: ['POST'],
    caller: 'user',
    verifyJwt: true,
    handler: ({ outside, log }) =>
      createDeleteHandler({
        getClaims,
        deleteAccount: outside.deleteAccount,
        sendConfirmation: outside.sendConfirmation,
        deleteAnalytics: outside.deleteAnalytics,
        background: () => {},
        now: () => now,
        log,
      }),
    body: { valid: { reason: 'other' }, refused: { reason: [7, true, ['other'], {}] } },
  },
  'export-account': {
    methods: ['POST'],
    caller: 'user',
    verifyJwt: true,
    handler: ({ outside, log }) => createExportHandler({ getClaims, pull: outside.pull, log }),
    body: { valid: { client_id: id }, refused: { client_id: [7, true, null, [id], {}] } },
  },
  'redeem-promo': {
    methods: ['POST'],
    caller: 'user',
    verifyJwt: true,
    handler: ({ outside, log }) => createRedeemHandler({ getClaims, redeem: outside.redeem, log }),
    body: { valid: { code }, refused: { code: [7, true, null, [code], {}] } },
  },
  'send-due-reminders': {
    methods: ['POST'],
    caller: 'bearer secret',
    verifyJwt: false,
    handler: ({ outside, log }) => createSendDueRemindersHandler({ store: outside, secret, log }),
    secretName: 'REMINDER_JOBS_SECRET',
  },
  'send-pending-sms': {
    methods: ['POST'],
    caller: 'bearer secret',
    verifyJwt: false,
    handler: ({ outside, log }) =>
      createSendPendingSmsHandler({ store: outside, gateway: outside, secret, billing: true, log }),
    secretName: 'REMINDER_JOBS_SECRET',
  },
  'sms-webhook': {
    methods: ['GET'],
    caller: 'path secret',
    verifyJwt: false,
    handler: ({ outside, log }) => createSmsWebhookHandler({ store: outside, secret, log }),
    secretName: 'SMS_WEBHOOK_SECRET',
    callerProvedInOwnTest: true, // S147 in sms-webhook/handler_test.ts
  },
  'waitlist-confirm': {
    methods: ['POST', 'OPTIONS'],
    caller: 'website',
    verifyJwt: false,
    handler: ({ outside, log }) => createConfirmHandler({ store: outside, config: testConfig, log }),
    body: { valid: { token: confirmToken }, refused: { token: [7, true, null, [confirmToken], {}] } },
  },
  'waitlist-launch-mail': {
    methods: ['POST'],
    caller: 'bearer secret',
    verifyJwt: false,
    handler: ({ outside, log }) =>
      createLaunchMailHandler({ store: outside, email: outside, config: testConfig, secret, log }),
    body: { valid: { limit: 1 }, refused: { limit: ['1', true, null, [1], {}] } },
    secretName: 'WAITLIST_LAUNCH_SECRET',
    callerProvedInOwnTest: true, // S63 in waitlist-launch-mail/handler_test.ts
  },
  'waitlist-signup': {
    methods: ['POST', 'OPTIONS'],
    caller: 'website',
    verifyJwt: false,
    handler: ({ outside, log }) =>
      createSignupHandler({
        store: outside,
        email: outside,
        config: testConfig,
        clientKey: () => Promise.resolve('client'),
        log,
      }),
    body: {
      valid: { email, phone, consent: true },
      refused: {
        email: [7, true, null, [email], {}, `\0${email}`],
        trade: [7, true, ['chimney'], {}],
        answers: [
          7,
          true,
          'chimney',
          ['chimney'],
          // Keys outside the survey. Parsed, so that `__proto__` is a key like the others.
          ...['constructor', 'toString', '__proto__', 'hasOwnProperty'].map((key) => JSON.parse(`{"${key}":"x"}`)),
        ],
        phone: [601234567, true, [phone], {}],
        consent: [1, 'true', null, [true], {}],
      },
    },
  },
  'waitlist-unsubscribe': {
    methods: ['GET', 'POST', 'OPTIONS'],
    caller: 'website or mail client',
    verifyJwt: false,
    handler: ({ outside, log }) => createUnsubscribeHandler({ store: outside, config: testConfig, log }),
    body: { valid: { token: confirmToken }, refused: { token: [7, true, null, [confirmToken], {}] } },
  },
};

/** The handler of [name] with fakes: [calls] are the store and gateway calls, [logs] every line it wrote. */
function setUp(name: string) {
  const calls: string[] = [];
  const logs: string[] = [];
  const outside = new Proxy({}, {
    get: (_, call) => () => {
      calls.push(String(call));
      return Promise.reject(new Error(databaseText));
    },
  });
  const handler = functions[name].handler({ outside, log: (line) => logs.push(line) });
  const run = async (request: Request) => {
    const { log, info, debug, warn, error } = console;
    console.log =
      console.info =
      console.debug =
      console.warn =
      console.error =
        (...args: unknown[]) =>
          void logs.push(args.map((arg) => typeof arg === 'string' ? arg : Deno.inspect(arg)).join(' '));
    try {
      const response = await handler(request);
      const headers = [...response.headers].map((header) => header.join(': '));
      return { status: response.status, text: [...headers, await response.text()].join('\n') };
    } finally {
      Object.assign(console, { log, info, debug, warn, error });
    }
  };
  return { calls, logs, run };
}

interface Parts {
  method?: string;
  /** The raw body; the row's valid body when left out. */
  body?: string;
  credential?: Credential;
}

/** Where a caller's credential goes: the headers, or the end of the path. */
interface Credential {
  headers?: Record<string, string>;
  path?: string;
}

const bearer = (token: string): Credential => ({ headers: { authorization: `Bearer ${token}` } });

const rightCredential: Record<Caller, Credential> = {
  'user': bearer(userToken),
  'bearer secret': bearer(secret),
  'path secret': { path: `/${secret}` },
  'website': { headers: { origin: testConfig.siteUrl } },
  'website or mail client': { headers: { origin: testConfig.siteUrl } },
};

/** Without a credential, with a wrong one, with an empty one. The website's is its origin, which only browsers send. */
const refusedCredentials: Record<Caller, Credential[]> = {
  'user': [{}, bearer(wrong), bearer(anonToken), bearer('')],
  'bearer secret': [{}, bearer(wrong), { headers: { authorization: secret } }, bearer('')],
  'path secret': [{}, { path: `/${wrong}` }, { path: '/' }],
  'website': [{ headers: { origin: `https://${wrong}.example.org` } }, { headers: { origin: '' } }],
  'website or mail client': [{ headers: { origin: `https://${wrong}.example.org` } }, { headers: { origin: '' } }],
};

/** A request [name] accepts, except for [parts]. */
function request(name: string, parts: Parts = {}): Request {
  const { methods, caller, body } = functions[name];
  const method = parts.method ?? (methods.includes('POST') ? 'POST' : methods[0]);
  const credential = parts.credential ?? rightCredential[caller];
  const query = new URLSearchParams({ MsgId: 'canary-input', status: '404', idx: id.replaceAll('-', ''), to: phone });
  const url = `https://api.example.com/functions/v1/${name}${credential.path ?? ''}${
    caller === 'path secret' ? `?${query}` : ''
  }`;
  // Also for a function that reads none, so a row without `body` shows when that changes.
  const hasBody = method !== 'GET' && method !== 'HEAD';
  return new Request(url, {
    method,
    headers: { ...(hasBody ? { 'content-type': 'application/json' } : {}), ...credential.headers },
    body: hasBody ? parts.body ?? JSON.stringify(body?.valid ?? {}) : undefined,
  });
}

/** Not JSON, JSON of another type, and each field of the row with each of its refused values. */
function badBodies({ valid, refused }: NonNullable<Rule['body']>): string[] {
  const fields = Object.entries(refused).flatMap(([field, values]) =>
    values.map((value) => JSON.stringify({ ...valid, [field]: value }))
  );
  return ['canary-input', 'null', '["canary-input"]', '7', '"canary-input"', ...fields];
}

const isRefusal = (status: number) => status >= 400 && status < 500;

Deno.test('S409: every function has a row, and its verify_jwt is the one in config.toml', async () => {
  const root = new URL('../', import.meta.url);
  const folders: string[] = [];
  for await (const { name, isDirectory } of Deno.readDir(root)) {
    if (!isDirectory) continue;
    for await (const file of Deno.readDir(new URL(`${name}/`, root))) if (file.name === 'index.ts') folders.push(name);
  }
  assertEquals(folders.sort(), Object.keys(functions).sort());

  const config = await Deno.readTextFile(new URL('../config.toml', root));
  const settings = [...config.matchAll(/^\[functions\.([\w-]+)\]\n(?:(?!\[).*\n)*?verify_jwt = (true|false)$/gm)]
    .map(([, name, value]) => [name, value === 'true']);
  const rows = Object.entries(functions).map(([name, { verifyJwt }]) => [name, verifyJwt]);
  assertEquals(Object.fromEntries(settings), Object.fromEntries(rows));
});

Deno.test('S410: a method outside the row is refused, and nothing is called', async () => {
  for (const [name, { methods }] of Object.entries(functions)) {
    for (const method of ['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']) {
      if (methods.includes(method)) continue;
      const { calls, run } = setUp(name);

      assertEquals((await run(request(name, { method }))).status, 405, `${method} ${name}`);
      assertEquals(calls, [], `${method} ${name}`);
    }
  }
});

Deno.test('S411: a caller without the right credential is refused before the body is read', async () => {
  for (const [name, { caller, callerProvedInOwnTest }] of Object.entries(functions)) {
    if (callerProvedInOwnTest) continue;
    for (const credential of refusedCredentials[caller]) {
      const { calls, run } = setUp(name);
      const refused = request(name, { credential });

      const { status } = await run(refused);

      const what = `${name} ${JSON.stringify(credential)}`;
      assert(status === 401 || status === 403, `${what}: ${status}`);
      assertEquals(refused.bodyUsed, false, what);
      assertEquals(calls, [], what);
    }
  }
});

Deno.test('S411: a function with a secret does not start while the secret is unset or blank', async () => {
  const { get } = Deno.env;
  const { serve } = Deno;
  let served = 0;
  Deno.serve = (() => void served++) as unknown as typeof Deno.serve;
  try {
    for (const [name, { caller, secretName }] of Object.entries(functions)) {
      assertEquals(secretName !== undefined, caller === 'bearer secret' || caller === 'path secret', name);
      if (secretName === undefined) continue;
      for (const value of [undefined, '', ' ']) {
        Deno.env.get = (key) => key === secretName ? value : 'set';
        // A new query runs the module again.
        const entry = new URL(`../${name}/index.ts?${secretName}=${value}`, import.meta.url).href;
        await assertRejects(() => import(entry), Error, `missing ${secretName}`);
      }
    }
    assertEquals(served, 0);
  } finally {
    Deno.env.get = get;
    Deno.serve = serve;
  }
});

Deno.test('S412: a body that is not the JSON the function reads is refused, and nothing is called', async () => {
  for (const [name, { body }] of Object.entries(functions)) {
    if (body === undefined) continue;
    for (const bad of badBodies(body)) {
      const { calls, run } = setUp(name);

      const { status } = await run(request(name, { body: bad }));

      assert(isRefusal(status), `${name} ${bad}: ${status}`);
      assertEquals(calls, [], `${name} ${bad}`);
    }
  }
});

// An error the database answers with, and a bad client id: redeem-promo/ and export-account/handler_test.ts.
// What the gateway says: S91 in send-pending-sms/handler_test.ts, and "the logs never hold an address..." in waitlist-launch-mail/handler_test.ts.
Deno.test('S413: answers and logs do not quote the caller', async () => {
  for (const [name, { methods, caller, body }] of Object.entries(functions)) {
    const refused = [
      request(name, { method: methods.includes('PUT') ? 'PATCH' : 'PUT' }),
      ...refusedCredentials[caller].map((credential) => request(name, { credential })),
      ...(body === undefined ? [] : badBodies(body).map((bad) => request(name, { body: bad }))),
    ];
    for (const [i, sent] of [...refused, request(name)].entries()) {
      const { calls, logs, run } = setUp(name);

      const { status, text } = await run(sent);

      if (i < refused.length) {
        assert(isRefusal(status), `${name}: ${status}`);
      } else {
        assertEquals(status, 500, name);
        assert(calls.length > 0, name);
        if (body === undefined) assertEquals(sent.bodyUsed, false, `${name} reads a body: add it to the row`);
      }
      assert(!text.includes(databaseText), `${name} answers ${text}`);
      for (const input of inputs) {
        for (const line of [text, ...logs]) assert(!line.includes(input), `${name} writes ${line}`);
      }
    }
  }
});
