import { type SentSms, type SmsGateway, SmsGatewayError, type SmsMessage } from './sms_gateway.ts';

/** SMSAPI.pl's send endpoint. An SMSAPI.com account would use api.smsapi.com. */
export const smsapiEndpoint = 'https://api.smsapi.pl/sms.do';

/**
 * Error codes worth another attempt later: the ones SMSAPI's docs say to try
 * again on (200 unsuccessful submission, 202 too many simultaneous requests,
 * 203 too many requests), its two internal errors (201, 999), which are this
 * API's 5xx, and the account's own state (101, 102 authorisation, 103 no
 * credit, 105 IP filter): the message is fine, and once the operator fixes the
 * token or tops up, it can go out, so one bad run must not fail every reminder.
 * A refusal of the message itself (13 number, 14 sender, 11/12 length) is final.
 */
const retryableCodes = new Set([101, 102, 103, 105, 200, 201, 202, 203, 999]);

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
    if (message.from !== undefined) form.set('from', message.from);

    let response: Response;
    try {
      response = await this.fetchFn(smsapiEndpoint, {
        method: 'POST',
        headers: { 'authorization': `Bearer ${this.token}` },
        body: form,
      });
    } catch (error) {
      throw new SmsGatewayError(`smsapi: request failed: ${error}`, true);
    }

    const body = await response.json().catch(() => ({}));
    if (typeof body?.error === 'number') {
      // Only the code and SMSAPI's text: `invalid_numbers` echoes the recipient,
      // and this message ends up in `reminders.error`.
      const reason = typeof body.message === 'string' ? body.message : 'no message';
      throw new SmsGatewayError(`smsapi: error ${body.error} ${reason}`, retryableCodes.has(body.error));
    }
    if (!response.ok) {
      // 401 and 403 are the account's state, like codes 101–105 above.
      const retryable = [401, 403, 429].includes(response.status) || response.status >= 500;
      throw new SmsGatewayError(`smsapi: ${response.status} ${response.statusText}`, retryable);
    }
    // The id is a 19-digit string; kept as text, never parsed.
    const id = body?.list?.[0]?.id;
    if (typeof id !== 'string' || id === '') {
      throw new SmsGatewayError('smsapi: response without a message id', false);
    }
    return { providerMessageId: id };
  }
}
