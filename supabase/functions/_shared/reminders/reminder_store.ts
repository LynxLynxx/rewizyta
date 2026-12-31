import type { DueSmsData } from './render_due_sms.ts';

/** One reminder still to create, decrypted (`due_reminders_to_create`). */
export interface DueReminder extends DueSmsData {
  client_id: string;
  offset_days: number;
  send_at: string;
  /** Null when the reminder covers more than one piece of equipment. */
  equipment_id: string | null;
  client_phone: string;
}

/** What `create_due_reminders` takes: it encrypts `phone` and `body`. */
export interface NewReminder {
  client_id: string;
  due_on: string;
  offset_days: number;
  send_at: string;
  equipment_id: string | null;
  phone: string;
  body: string;
}

/** The database behind the reminder job. */
export interface ReminderStore {
  dueReminderAccounts(): Promise<string[]>;
  dueRemindersToCreate(userId: string, now: Date): Promise<DueReminder[]>;
  /** Returns how many were inserted; a reminder that exists is skipped. */
  createDueReminders(userId: string, reminders: NewReminder[]): Promise<number>;
}

/** One reminder taken for sending, decrypted (`claim_due_sms`). */
export interface ClaimedSms {
  id: string;
  user_id: string;
  phone: string;
  body: string;
  /** Null until a sender name is approved. */
  sender: string | null;
}

/** The database behind the sending job. */
export interface SmsQueueStore {
  /** Cancels what no longer applies and fails what is too late. */
  settleDueSms(): Promise<void>;
  /** Marks one reminder sent and returns it; null when none may go out. [billing] applies the paid period and the monthly limit. */
  claimDueSms(billing: boolean): Promise<ClaimedSms | null>;
  /** Stores the gateway's id, or, with [error], marks the reminder failed. */
  finishDueSms(id: string, providerMessageId: string | null, error: string | null): Promise<void>;
  /** Back to pending. */
  releaseDueSms(id: string): Promise<void>;
}

/** The database behind the delivery webhook. */
export interface SmsDeliveryStore {
  /** Delivered, or, with [error], failed. True when the row changed. */
  recordSmsDelivery(id: string, providerMessageId: string | null, error: string | null): Promise<boolean>;
}
