import { assertEquals, assertInstanceOf, assertThrows } from 'jsr:@std/assert@1';
import { ConsoleSmsGateway } from './console_sms_gateway.ts';
import { createSmsGateway } from './create_sms_gateway.ts';
import { SmsapiSmsGateway } from './smsapi_sms_gateway.ts';

const env = (values: Record<string, string>) => (name: string) => values[name];

const smsapi = {
  SMS_PROVIDER: 'smsapi',
  SMSAPI_TOKEN: 't',
  SMS_WEBHOOK_SECRET: 'fake-secret_1',
  SUPABASE_URL: 'https://api.example.com/',
};

const notifyUrl = (values: Record<string, string>) => (createSmsGateway(env(values)) as SmsapiSmsGateway).notifyUrl;

Deno.test('createSmsGateway picks the adapter named by SMS_PROVIDER', () => {
  assertInstanceOf(createSmsGateway(env({ SMS_PROVIDER: 'console' })), ConsoleSmsGateway);
  assertInstanceOf(createSmsGateway(env(smsapi)), SmsapiSmsGateway);
});

Deno.test('createSmsGateway refuses to guess', () => {
  assertThrows(() => createSmsGateway(env({})), Error, 'SMS_PROVIDER');
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'serwersms' })), Error, 'serwersms');
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'smsapi' })), Error, 'SMSAPI_TOKEN');
  // Trimmed, so a token set from a file loses its newline and a blank one counts as unset.
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'smsapi', SMSAPI_TOKEN: ' \n' })), Error, 'SMSAPI_TOKEN');
});

Deno.test('S148: the delivery report address is built from the base and the secret', () => {
  assertEquals(notifyUrl(smsapi), 'https://api.example.com/functions/v1/sms-webhook/fake-secret_1');
  assertEquals(
    notifyUrl({ ...smsapi, SMS_FUNCTIONS_URL: 'https://reports.example.com/fn/', SMS_WEBHOOK_SECRET: 'abc\n' }),
    'https://reports.example.com/fn/sms-webhook/abc',
  );
});

Deno.test('S148: smsapi needs a secret that fits in one path segment', () => {
  for (const secret of ['', ' ', 'a/b', 'a?b', 'a b']) {
    assertThrows(
      () => createSmsGateway(env({ ...smsapi, SMS_WEBHOOK_SECRET: secret })),
      Error,
      'SMS_WEBHOOK_SECRET',
    );
  }
  assertThrows(() => createSmsGateway(env({ ...smsapi, SUPABASE_URL: '' })), Error, 'SMS_FUNCTIONS_URL');
});
