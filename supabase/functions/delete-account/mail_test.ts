import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1';
import { fakeGetClaims, now, post, userClaims } from '../_shared/auth_testing.ts';
import { createDeleteHandler } from './handler.ts';
import { createConfirmationSender, deletedAccountMail } from './mail.ts';

const sentences = [
  'Dzień dobry,',
  'usunęliśmy Twoje konto w Rewizycie razem z danymi: profilem, klientami, urządzeniami, wizytami i historią SMS-ów. Zaplanowane SMS-y już nie wyjdą.',
  'Z kopii zapasowych dane znikną w ciągu 30 dni.',
  'Zapis na listę oczekujących jest osobny. Możesz się z niej wypisać linkiem w mailu z kodem.',
  'Jeśli konto usunął ktoś inny, odpisz na tę wiadomość.',
  'Rewizyta',
];

// A made-up project ref.
const ref = 'abc';

const complete = {
  EMAIL_PROVIDER: 'console',
  ACCOUNT_FROM_EMAIL: 'account@example.com',
  ACCOUNT_REPLY_TO: 'reply@example.com',
};

function setUp(settings: Record<string, string>) {
  const logs: string[] = [];
  const send = createConfirmationSender((name) => settings[name], (line) => logs.push(line));
  return { send, logs };
}

/**
 * What the console adapter prints for one mail with [settings]. The sender is
 * built inside: the adapter keeps the `console.log` it was constructed with.
 */
async function printed(settings: Record<string, string>): Promise<{ mail: string; logs: string[] }> {
  const lines: string[] = [];
  const log = console.log;
  console.log = (line: string) => void lines.push(line);
  try {
    const { send, logs } = setUp(settings);
    await send!('a@example.com');
    return { mail: lines.join('\n'), logs };
  } finally {
    console.log = log;
  }
}

Deno.test('the text and the HTML hold the approved sentences and no link', () => {
  const mail = deletedAccountMail();

  assertEquals(mail.subject, 'Konto w Rewizycie zostało usunięte');
  assertEquals(mail.text.split('\n\n'), sentences);
  assertEquals([...mail.html.matchAll(/<p>(.*?)<\/p>/g)].map((match) => match[1]), sentences);
  assertStringIncludes(mail.html, '<html lang="pl">');
  for (const part of [mail.text, mail.html]) {
    assert(!part.includes('http'));
    assert(!part.includes('<a '));
    assert(!part.includes('@'));
  }
});

Deno.test('each missing or wrong setting gives no sender and one log line naming it', () => {
  const cases: [Record<string, string>, string][] = [
    [{ ...complete, EMAIL_PROVIDER: '' }, 'EMAIL_PROVIDER'],
    [{ ...complete, EMAIL_PROVIDER: 'pigeon' }, 'EMAIL_PROVIDER'],
    [{ ...complete, EMAIL_PROVIDER: 'brevo' }, 'BREVO_API_KEY'],
    [{ ...complete, ACCOUNT_FROM_EMAIL: ' ' }, 'ACCOUNT_FROM_EMAIL'],
    [{}, 'EMAIL_PROVIDER'],
    // S426: a hosted project sends no confirmation through the console.
    [{ ...complete, SUPABASE_URL: `https://${ref}.supabase.co` }, 'EMAIL_PROVIDER=console'],
  ];

  for (const [settings, name] of cases) {
    const { send, logs } = setUp(settings);
    assertEquals(send, null, name);
    assertEquals(logs.length, 1, name);
    assertStringIncludes(logs[0], name);
  }
});

Deno.test('with complete settings the mail carries the sender and the reply address', async () => {
  const { mail, logs } = await printed(complete);

  assertStringIncludes(mail, 'From: Rewizyta <account@example.com>');
  assertStringIncludes(mail, 'To: a@example.com');
  assertStringIncludes(mail, 'Reply-To: reply@example.com');
  assertStringIncludes(mail, deletedAccountMail().text);
  assertEquals(logs, []);
});

Deno.test('the reply address is optional', async () => {
  const { mail } = await printed({ ...complete, ACCOUNT_REPLY_TO: '' });

  assert(!mail.includes('Reply-To'));
});

Deno.test('without mail set up the deletion still answers 200', async () => {
  const handler = createDeleteHandler({
    getClaims: fakeGetClaims({ fresh: userClaims() }),
    deleteAccount: () => Promise.resolve({ data: 'a@example.com', error: null }),
    sendConfirmation: setUp({}).send,
    deleteAnalytics: null,
    background: () => {
      throw new Error('nothing to run');
    },
    now: () => now,
    log: (line) => {
      throw new Error(line);
    },
  });

  const response = await handler(post('https://api.example.com/functions/v1/delete-account', 'fresh'));

  assertEquals(response.status, 200);
});
