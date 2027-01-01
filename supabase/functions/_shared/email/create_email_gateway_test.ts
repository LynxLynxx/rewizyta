import { assertInstanceOf, assertThrows } from 'jsr:@std/assert@1';
import { BrevoEmailGateway } from './brevo_email_gateway.ts';
import { ConsoleEmailGateway } from './console_email_gateway.ts';
import { createEmailGateway } from './create_email_gateway.ts';

// A made-up project ref.
const ref = 'abc';

const env = (values: Record<string, string>) => (name: string) => values[name];

Deno.test('createEmailGateway picks the adapter named by EMAIL_PROVIDER', () => {
  assertInstanceOf(createEmailGateway(env({ EMAIL_PROVIDER: 'console' })), ConsoleEmailGateway);
  assertInstanceOf(
    createEmailGateway(env({ EMAIL_PROVIDER: 'brevo', BREVO_API_KEY: 'k' })),
    BrevoEmailGateway,
  );
});

Deno.test('createEmailGateway refuses to guess', () => {
  assertThrows(() => createEmailGateway(env({})), Error, 'EMAIL_PROVIDER');
  assertThrows(() => createEmailGateway(env({ EMAIL_PROVIDER: 'sendgrid' })), Error, 'sendgrid');
  assertThrows(() => createEmailGateway(env({ EMAIL_PROVIDER: 'brevo' })), Error, 'BREVO_API_KEY');
});

Deno.test('S426: the console gateway does not start on a hosted project', () => {
  const create = (url: string) => createEmailGateway(env({ EMAIL_PROVIDER: 'console', SUPABASE_URL: url }));

  for (
    const url of [
      `https://${ref}.supabase.co:443`,
      `https://${ref}.supabase.co/`,
      ` HTTPS://${ref.toUpperCase()}.SUPABASE.CO\n`,
    ]
  ) {
    assertThrows(() => create(url), Error, 'EMAIL_PROVIDER=console');
  }
});

Deno.test('S426: the console gateway starts locally and on a self-hosted server', () => {
  const urls = [
    'http://127.0.0.1:54321',
    'http://kong:8000',
    'https://api.example.com',
    'https://supabase.co.example.com',
    `https://${ref}.supabase.co.example.com`,
    '',
    'not a url',
  ];

  for (const url of urls) {
    assertInstanceOf(
      createEmailGateway(env({ EMAIL_PROVIDER: 'console', SUPABASE_URL: url })),
      ConsoleEmailGateway,
      url,
    );
  }
});
