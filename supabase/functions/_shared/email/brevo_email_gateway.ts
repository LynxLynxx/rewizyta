import {
  type EmailGateway,
  EmailGatewayError,
  type EmailMessage,
  type SentEmail,
  unsubscribeHeaders,
} from './email_gateway.ts';

export const brevoEndpoint = 'https://api.brevo.com/v3/smtp/email';

/** How long one send may take; past it the mail may or may not have gone out. */
const brevoTimeoutMs = 10_000;

/**
 * `EMAIL_PROVIDER=brevo`: Brevo's transactional API (Paris; free plan of 300
 * mails a day). Only the plain send endpoint is used; Brevo's contact lists
 * and templates are not, because the list lives in `waitlist_signups`.
 */
export class BrevoEmailGateway implements EmailGateway {
  constructor(
    private readonly apiKey: string,
    private readonly fetchFn: typeof fetch = fetch,
  ) {}

  async send(message: EmailMessage): Promise<SentEmail> {
    const headers = unsubscribeHeaders(message);
    let response: Response;
    try {
      response = await this.fetchFn(brevoEndpoint, {
        method: 'POST',
        headers: {
          'accept': 'application/json',
          'content-type': 'application/json',
          'api-key': this.apiKey,
        },
        // The key and the mail go to this address only.
        redirect: 'error',
        body: JSON.stringify({
          sender: message.from,
          to: [message.to],
          subject: message.subject,
          textContent: message.text,
          htmlContent: message.html,
          ...(message.replyTo === undefined ? {} : { replyTo: message.replyTo }),
          // Left out when empty: Brevo may refuse an empty object.
          ...(Object.keys(headers).length === 0 ? {} : { headers }),
        }),
        signal: AbortSignal.timeout(brevoTimeoutMs),
      });
    } catch (error) {
      // Brevo may have got the request, so a retry could deliver the mail twice.
      if (error instanceof DOMException && error.name === 'TimeoutError') {
        throw new EmailGatewayError(
          `brevo: no answer in ${brevoTimeoutMs / 1000} s; it may have been sent`,
          false,
          true,
        );
      }
      throw new EmailGatewayError(`brevo: request failed: ${error}`, true);
    }

    const body = await response.json().catch(() => ({}));
    if (!response.ok) {
      const retryable = response.status === 429 || response.status >= 500;
      const reason = typeof body?.message === 'string' ? body.message : response.statusText;
      // Brevo's codes are words such as `invalid_parameter`.
      const code = typeof body?.code === 'string' && /^[a-z_]{1,40}$/.test(body.code) ? ` ${body.code}` : '';
      throw new EmailGatewayError(`brevo: ${response.status} ${reason}`, retryable, false, `${response.status}${code}`);
    }
    if (typeof body?.messageId !== 'string' || body.messageId === '') {
      throw new EmailGatewayError('brevo: response without messageId', false, true);
    }
    return { providerMessageId: body.messageId };
  }
}
