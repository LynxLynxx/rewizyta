/**
 * What every SMS vendor can do: send one text to one number. Vendor extras
 * (templates, contact groups, scheduling, short links) are deliberately left
 * out so switching vendors is one class and one secret (docs/TRD.md,
 * "Messaging: start free, swap by config"). Adapters are chosen by
 * `SMS_PROVIDER` in `create_sms_gateway.ts`.
 */
export interface SmsGateway {
  send(message: SmsMessage): Promise<SentSms>;
}

export interface SmsMessage {
  /** The recipient in E.164, `+48…`. */
  to: string;
  /** The rendered text, sent as is. */
  body: string;
  /**
   * The registered alphanumeric sender (`profiles.sms_sender_name`, e.g.
   * `KOMINIARZ`). Null, empty or unset until the vendor approves one; the
   * vendor's default sender is used then.
   */
  from?: string | null;
  /**
   * Our id for the message: the vendor refuses a second message with it and
   * returns it in its delivery report.
   */
  reference?: string;
}

export interface SentSms {
  /** The vendor's id for the message, for matching delivery reports later. */
  providerMessageId: string;
}

/** The vendor refused or could not be reached. */
export class SmsGatewayError extends Error {
  constructor(
    message: string,
    /**
     * True when trying again later may succeed: the network, a rate limit, the
     * vendor's own fault, or our account at the vendor (token, credit) that the
     * operator can fix. False when the vendor refused this message itself.
     */
    readonly retryable: boolean,
    /** The vendor already has a message with this reference. */
    readonly alreadySent = false,
    /** The refusal is about this one number only and says nothing of the gateway. */
    readonly aboutThisNumber = false,
  ) {
    super(message);
    this.name = 'SmsGatewayError';
  }
}
