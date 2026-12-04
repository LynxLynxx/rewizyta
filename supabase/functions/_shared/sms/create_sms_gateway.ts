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
      return new ConsoleSmsGateway();
    case 'smsapi': {
      // Trimmed: a token set from a file keeps its newline, which fetch refuses in a header.
      const token = env('SMSAPI_TOKEN')?.trim();
      if (!token) throw new Error('SMSAPI_TOKEN is not set');
      return new SmsapiSmsGateway(token);
    }
    default:
      throw new Error(`SMS_PROVIDER must be one of console, smsapi (got ${provider ?? 'nothing'})`);
  }
}
