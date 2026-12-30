// sms-webhook: SMSAPI's delivery reports (no JWT; see config.toml).
import { SupabaseReminderStore } from '../_shared/reminders/supabase_reminder_store.ts';
import { createAdminClient } from '../_shared/supabase_admin.ts';
import { createSmsWebhookHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);

const secret = env('SMS_WEBHOOK_SECRET')?.trim();
if (!secret) throw new Error('sms-webhook: missing SMS_WEBHOOK_SECRET');

Deno.serve(createSmsWebhookHandler({
  store: new SupabaseReminderStore(createAdminClient(env)),
  secret,
}));
