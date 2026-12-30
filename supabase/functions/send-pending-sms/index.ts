// send-pending-sms: the scheduled job sends the pending reminders (no JWT; see config.toml).
import { SupabaseReminderStore } from '../_shared/reminders/supabase_reminder_store.ts';
import { createSmsGateway } from '../_shared/sms/create_sms_gateway.ts';
import { createAdminClient } from '../_shared/supabase_admin.ts';
import { createSendPendingSmsHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);

const secret = env('REMINDER_JOBS_SECRET')?.trim();
if (!secret) throw new Error('send-pending-sms: missing REMINDER_JOBS_SECRET');

Deno.serve(createSendPendingSmsHandler({
  store: new SupabaseReminderStore(createAdminClient(env)),
  gateway: createSmsGateway(env),
  secret,
}));
