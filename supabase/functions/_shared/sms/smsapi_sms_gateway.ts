import { type SentSms, type SmsGateway, SmsGatewayError, type SmsMessage } from './sms_gateway.ts';

/** SMSAPI.pl's send endpoint. An SMSAPI.com account would use api.smsapi.com. */
export const smsapiEndpoint = 'https://api.smsapi.pl/sms.do';

/** How long one send may take; past it the message may or may not have gone out. */
const smsapiTimeoutMs = 15_000;

/**
 * Error codes worth another attempt later: the ones SMSAPI's docs say to try
 * again on (200 unsuccessful submission, 202 too many simultaneous requests,
 * 203 too many requests), its two internal errors (201, 999), which are this
 * API's 5xx, limits that pass with time (52 too many attempts to one number in
 * a minute, 74 outside the account's sending hours, 96 the country's volume
 * limit) and the account's own state (101, 102 authorisation, 103 no credit,
 * 105 IP filter) and our own settings (70 a wrong callback address): the message
 * is fine, and once the operator fixes the token or tops up, it can go out, so
 * one bad run must not fail every reminder. Every
 * other code, a refusal of the message itself (13 number, 14 sender, 11/12
 * length) included, is final.
 */
const retryableCodes = new Set([52, 70, 74, 96, 101, 102, 103, 105, 200, 201, 202, 203, 999]);

/**
 * `SMS_PROVIDER=smsapi`: SMSAPI's `sms.do` (Poland, pay-as-you-go), one
 * message per call, authorised by an OAuth token from the SMSAPI panel.
 * SMSAPI documents no HTTP status for a refused message: the JSON body
 * carries `error` and `message`, so the body decides, whatever the status.
 */
export class SmsapiSmsGateway implements SmsGateway {
  constructor(
    private readonly token: string,
    private readonly fetchFn: typeof fetch = fetch,
    /** Where SMSAPI sends the delivery reports; without it, none are asked for. */
    readonly notifyUrl?: string,
  ) {}

  async send(message: SmsMessage): Promise<SentSms> {
    const form = new URLSearchParams({
      // E.164 without the plus: SMSAPI documents digits only (48xxxxxxxxx).
      to: message.to.replace(/^\+/, ''),
      message: message.body,
      format: 'json',
      // The Polish and English docs disagree on the default, so never rely on it.
      encoding: 'utf-8',
    });
    if (this.notifyUrl) form.set('notify_url', this.notifyUrl);
    // Null or empty until a sender is approved: SMSAPI uses the account's default then.
    if (message.from) form.set('from', message.from);
    if (message.reference) {
      // SMSAPI documents idx as letters and digits only, so a UUID goes without hyphens.
      form.set('idx', message.reference.replaceAll('-', ''));
      form.set('check_idx', '1');
    }

    let response: Response;
    try {
      response = await this.fetchFn(smsapiEndpoint, {
        method: 'POST',
        headers: { 'authorization': `Bearer ${this.token}` },
        body: form,
        // The token and the message go to this address only.
        redirect: 'error',
        signal: AbortSignal.timeout(smsapiTimeoutMs),
      });
    } catch (error) {
      // A timeout usually means SMSAPI got the request and answers slowly, so a
      // retry would likely send the message twice: final, like an unreadable reply.
      if (error instanceof DOMException && error.name === 'TimeoutError') {
        throw new SmsGatewayError(`smsapi: no answer in ${smsapiTimeoutMs / 1000} s; it may have been sent`, false);
      }
      throw new SmsGatewayError(`smsapi: request failed: ${error}`, true);
    }

    const body = await response.json().catch(() => ({}));
    refuseOnError(body);
    if (!response.ok) {
      // 401 and 403 are the account's state, like codes 101–105 above.
      const retryable = [401, 403, 429].includes(response.status) || response.status >= 500;
      throw new SmsGatewayError(`smsapi: ${response.status} ${response.statusText}`, retryable);
    }
    const entry = body?.list?.[0];
    refuseOnError(entry);
    // The id is a 19-digit string; kept as text, never parsed.
    if (typeof entry?.id !== 'string' || entry.id === '') {
      throw new SmsGatewayError('smsapi: accepted without a readable message id; it may have been sent', false);
    }
    return { providerMessageId: entry.id };
  }
}

/** Throws for an SMSAPI error code in [part], the whole reply or its one list entry. */
function refuseOnError(part: { error?: unknown; message?: unknown } | undefined): void {
  const code = errorCode(part?.error);
  if (code === undefined) return;
  // Only the code and SMSAPI's text, with any long digit run masked:
  // `invalid_numbers` and some texts name the recipient, and this message ends
  // up in `reminders.error`, which is not encrypted.
  const reason = typeof part?.message === 'string'
    ? part.message.replace(/\+?\d(?:[ -]?\d){8,}/g, '<number>')
    : 'no message';
  // 53: a message with this idx was accepted in the last 24 hours.
  // 52: too many attempts to this one number.
  throw new SmsGatewayError(`smsapi: error ${code} ${reason}`, retryableCodes.has(code), code === 53, code === 52);
}

/** SMSAPI's codes are numbers; a numeric string is read the same way. */
function errorCode(value: unknown): number | undefined {
  if (typeof value === 'number') return value;
  if (typeof value === 'string' && /^\d+$/.test(value)) return Number(value);
  return undefined;
}
