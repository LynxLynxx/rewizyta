// delete-account: deletes the caller's account, called by the app after a fresh password sign-in (see handler.ts).
import { createAdminClient, createUserClient } from '../_shared/supabase_admin.ts';
import { createDeleteHandler } from './handler.ts';
import { createConfirmationSender } from './mail.ts';
import { createAnalyticsEraser } from './posthog.ts';

// The Edge runtime's global: https://supabase.com/docs/guides/functions/background-tasks
declare const EdgeRuntime: { waitUntil(work: Promise<unknown>): void };

const env = (name: string) => Deno.env.get(name);
const admin = createAdminClient(env);

Deno.serve(createDeleteHandler({
  getClaims: (token) => createUserClient(env, token).auth.getClaims(token),
  deleteAccount: async (userId, reason) => await admin.rpc('delete_account', { p_user_id: userId, p_reason: reason }),
  sendConfirmation: createConfirmationSender(env, console.error),
  deleteAnalytics: createAnalyticsEraser(env, console.error),
  background: (work) => EdgeRuntime.waitUntil(work),
}));
