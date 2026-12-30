import type { SupabaseClient } from 'npm:@supabase/supabase-js@2';
import type { DueReminder, NewReminder, ReminderStore } from './reminder_store.ts';

/** [ReminderStore] over the service-role-only SQL functions, through PostgREST RPC. */
export class SupabaseReminderStore implements ReminderStore {
  constructor(private readonly client: SupabaseClient) {}

  dueReminderAccounts(): Promise<string[]> {
    return this.call<string[]>('due_reminder_accounts', {});
  }

  dueRemindersToCreate(userId: string, now: Date): Promise<DueReminder[]> {
    return this.call<DueReminder[]>('due_reminders_to_create', { p_user_id: userId, p_now: now.toISOString() });
  }

  createDueReminders(userId: string, reminders: NewReminder[]): Promise<number> {
    return this.call<number>('create_due_reminders', { p_user_id: userId, p_reminders: reminders });
  }

  /** Throws with the database's message only: its details can quote a row. */
  private async call<T>(fn: string, args: Record<string, unknown>): Promise<T> {
    const { data, error } = await this.client.rpc(fn, args);
    if (error) throw new Error(`${fn}: ${error.message}`);
    return data as T;
  }
}
