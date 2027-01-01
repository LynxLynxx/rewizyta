import { refuseConsoleOnHosted } from '../console_gateway.ts';
import type { Env } from '../supabase_admin.ts';
import { ConsoleSmsGateway } from './console_sms_gateway.ts';
import type { SmsGateway } from './sms_gateway.ts';
import { SmsapiSmsGateway } from './smsapi_sms_gateway.ts';

/**
 * The one place that knows which vendor is active. `SMS_PROVIDER` is a
 * function secret: `console` locally, `smsapi` on hosted projects. A new vendor
 * (SerwerSMS when volume pays for it) is one class plus one case here.
 */
export function createSmsGateway(env: Env): SmsGateway {
  const provider = env('SMS_PROVIDER');
  switch (provider) {
    case 'console':
      refuseConsoleOnHosted(env, 'SMS_PROVIDER');
      return new ConsoleSmsGateway();
    case 'smsapi': {
      // Trimmed: a token set from a file keeps its newline, which fetch refuses in a header.
      const token = env('SMSAPI_TOKEN')?.trim();
      if (!token) throw new Error('SMSAPI_TOKEN is not set');
      return new SmsapiSmsGateway(token, fetch, deliveryReportUrl(env));
    }
    default:
      throw new Error(`SMS_PROVIDER must be one of console, smsapi (got ${provider ?? 'nothing'})`);
  }
}

/** The sms-webhook function's address; its last path segment is the secret. */
function deliveryReportUrl(env: Env): string {
  const secret = env('SMS_WEBHOOK_SECRET')?.trim();
  // The message names the setting, never its value.
  if (!secret || !/^[A-Za-z0-9_-]+$/.test(secret)) {
    throw new Error('SMS_WEBHOOK_SECRET must be set, using only letters, digits, - and _');
  }
  const supabaseUrl = env('SUPABASE_URL')?.trim().replace(/\/+$/, '');
  const base = env('SMS_FUNCTIONS_URL')?.trim().replace(/\/+$/, '') ||
    (supabaseUrl ? `${supabaseUrl}/functions/v1` : undefined);
  if (!base) throw new Error('SMS_FUNCTIONS_URL is not set');
  return `${base}/sms-webhook/${secret}`;
}
