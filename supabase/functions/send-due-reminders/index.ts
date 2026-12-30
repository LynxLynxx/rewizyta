// send-due-reminders: the daily job creates the due reminders (no JWT; see config.toml).
import { SupabaseReminderStore } from '../_shared/reminders/supabase_reminder_store.ts';
import { createAdminClient } from '../_shared/supabase_admin.ts';
import { createSendDueRemindersHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);

const secret = env('REMINDER_JOBS_SECRET')?.trim();
if (!secret) throw new Error('send-due-reminders: missing REMINDER_JOBS_SECRET');

Deno.serve(createSendDueRemindersHandler({
  store: new SupabaseReminderStore(createAdminClient(env)),
  secret,
}));
