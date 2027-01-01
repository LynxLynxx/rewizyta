import type { SupabaseClient } from 'npm:@supabase/supabase-js@2.117.2';
import type {
  ClaimedSms,
  DueReminder,
  NewReminder,
  ReminderStore,
  SmsDeliveryStore,
  SmsQueueStore,
} from './reminder_store.ts';

/** [ReminderStore], [SmsQueueStore] and [SmsDeliveryStore] over the service-role-only SQL functions, through PostgREST RPC. */
export class SupabaseReminderStore implements ReminderStore, SmsQueueStore, SmsDeliveryStore {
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

  async settleDueSms(): Promise<void> {
    await this.call('settle_due_sms', {});
  }

  async claimDueSms(billing: boolean): Promise<ClaimedSms | null> {
    const rows = await this.call<ClaimedSms[]>('claim_due_sms', { p_billing: billing });
    return rows[0] ?? null;
  }

  async finishDueSms(id: string, providerMessageId: string | null, error: string | null): Promise<void> {
    await this.call('finish_due_sms', { p_id: id, p_provider_message_id: providerMessageId, p_error: error });
  }

  async releaseDueSms(id: string): Promise<void> {
    await this.call('release_due_sms', { p_id: id });
  }

  recordSmsDelivery(id: string, providerMessageId: string | null, error: string | null): Promise<boolean> {
    return this.call<boolean>('record_sms_delivery', {
      p_id: id,
      p_provider_message_id: providerMessageId,
      p_error: error,
    });
  }

  /** Throws with the database's message only: its details can quote a row. */
  private async call<T>(fn: string, args: Record<string, unknown>): Promise<T> {
    const { data, error } = await this.client.rpc(fn, args);
    if (error) throw new Error(`${fn}: ${error.message}`);
    return data as T;
  }
}
