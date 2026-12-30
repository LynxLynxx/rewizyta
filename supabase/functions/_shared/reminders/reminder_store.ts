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
