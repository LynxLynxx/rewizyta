import { assertInstanceOf, assertThrows } from 'jsr:@std/assert@1';
import { ConsoleSmsGateway } from './console_sms_gateway.ts';
import { createSmsGateway } from './create_sms_gateway.ts';
import { SmsapiSmsGateway } from './smsapi_sms_gateway.ts';

const env = (values: Record<string, string>) => (name: string) => values[name];

Deno.test('createSmsGateway picks the adapter named by SMS_PROVIDER', () => {
  assertInstanceOf(createSmsGateway(env({ SMS_PROVIDER: 'console' })), ConsoleSmsGateway);
  assertInstanceOf(createSmsGateway(env({ SMS_PROVIDER: 'smsapi', SMSAPI_TOKEN: 't' })), SmsapiSmsGateway);
});

Deno.test('createSmsGateway refuses to guess', () => {
  assertThrows(() => createSmsGateway(env({})), Error, 'SMS_PROVIDER');
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'serwersms' })), Error, 'serwersms');
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'smsapi' })), Error, 'SMSAPI_TOKEN');
  // Trimmed, so a token set from a file loses its newline and a blank one counts as unset.
  assertThrows(() => createSmsGateway(env({ SMS_PROVIDER: 'smsapi', SMSAPI_TOKEN: ' \n' })), Error, 'SMSAPI_TOKEN');
});
