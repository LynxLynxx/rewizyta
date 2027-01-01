import { createClient, type SupabaseClient } from 'npm:@supabase/supabase-js@2.117.2';

export type Env = (name: string) => string | undefined;

/**
 * A service-role client for functions that act without a user. Prefers the
 * new secret key (`SUPABASE_SECRET_KEYS`, a JSON map injected by the platform
 * and by `supabase functions serve`) and falls back to the legacy
 * `SUPABASE_SERVICE_ROLE_KEY` while projects still carry it.
 */
export function createAdminClient(env: Env): SupabaseClient {
  const url = env('SUPABASE_URL');
  const secretKeys = env('SUPABASE_SECRET_KEYS');
  const key = secretKeys ? JSON.parse(secretKeys).default : env('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !key) throw new Error('SUPABASE_URL and a secret key must be injected by the runtime');
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
}

/**
 * A client that acts as the user whose access token it carries, so RLS and the
 * user's grants apply. Uses the publishable key (`SUPABASE_PUBLISHABLE_KEYS`,
 * falling back to the legacy `SUPABASE_ANON_KEY`).
 */
export function createUserClient(env: Env, accessToken: string): SupabaseClient {
  const url = env('SUPABASE_URL');
  const publishableKeys = env('SUPABASE_PUBLISHABLE_KEYS');
  const key = publishableKeys ? JSON.parse(publishableKeys).default : env('SUPABASE_ANON_KEY');
  if (!url || !key) throw new Error('SUPABASE_URL and a publishable key must be injected by the runtime');
  return createClient(url, key, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${accessToken}` } },
  });
}
