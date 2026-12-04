import type { SentSms, SmsGateway, SmsMessage } from './sms_gateway.ts';

/** A message as the console gateway "sent" it. */
export interface LoggedSms extends SmsMessage {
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
    const providerMessageId = `console-${crypto.randomUUID()}`;
    this.sent.push({ ...message, providerMessageId });
    this.log(
      [
        `[sms:console] ${providerMessageId}`,
        ...(message.from === undefined ? [] : [`From: ${message.from}`]),
        `To: ${message.to}`,
        '',
        message.body,
      ].join('\n'),
    );
    return Promise.resolve({ providerMessageId });
  }
}
