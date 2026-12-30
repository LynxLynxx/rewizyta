import { type SentSms, type SmsGateway, SmsGatewayError, type SmsMessage } from './sms_gateway.ts';

/** A message as the console gateway "sent" it: no sender when it had none. */
export interface LoggedSms {
  to: string;
  body: string;
  from?: string;
  reference?: string;
  providerMessageId: string;
}

/**
 * `SMS_PROVIDER=console`: prints the message instead of sending it, so the
 * reminder functions run under `supabase functions serve` with no gateway
 * account. The log contains the client's number and the text, so it is for
 * local development only.
 */
export class ConsoleSmsGateway implements SmsGateway {
  /** Every message sent through this instance, oldest first. */
  readonly sent: LoggedSms[] = [];

  constructor(private readonly log: (line: string) => void = console.log) {}

  send(message: SmsMessage): Promise<SentSms> {
    const { reference } = message;
    if (reference && this.sent.some((sms) => sms.reference === reference)) {
      return Promise.reject(new SmsGatewayError(`console: ${reference} was already sent`, false, true));
    }
    const providerMessageId = `console-${crypto.randomUUID()}`;
    const from = message.from || undefined;
    this.sent.push({ to: message.to, body: message.body, from, reference, providerMessageId });
    this.log(
      [
        `[sms:console] ${providerMessageId}`,
        ...(from === undefined ? [] : [`From: ${from}`]),
        `To: ${message.to}`,
        '',
        message.body,
      ].join('\n'),
    );
    return Promise.resolve({ providerMessageId });
  }
}
