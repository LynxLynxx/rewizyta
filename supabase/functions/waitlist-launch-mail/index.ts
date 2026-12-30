// waitlist-launch-mail: the owner starts each batch by hand (no JWT; see config.toml).
import { createEmailGateway } from '../_shared/email/create_email_gateway.ts';
import { createAdminClient } from '../_shared/supabase_admin.ts';
import { loadWaitlistConfig } from '../_shared/waitlist/config.ts';
import { SupabaseWaitlistStore } from '../_shared/waitlist/supabase_waitlist_store.ts';
import { createLaunchMailHandler } from './handler.ts';

const env = (name: string) => Deno.env.get(name);

// Read here, not in loadWaitlistConfig: the public waitlist functions must start without it.
const secret = env('WAITLIST_LAUNCH_SECRET')?.trim();
if (!secret) throw new Error('waitlist-launch-mail: missing WAITLIST_LAUNCH_SECRET');

Deno.serve(createLaunchMailHandler({
  store: new SupabaseWaitlistStore(createAdminClient(env)),
  email: createEmailGateway(env),
  config: loadWaitlistConfig(env),
  secret,
}));
