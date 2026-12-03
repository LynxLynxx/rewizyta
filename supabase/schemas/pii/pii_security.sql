-- Postgres grants EXECUTE to PUBLIC by default and Supabase adds the API roles.
-- The key itself is reachable by nobody but the owner (the two security-definer
-- functions run as the owner); a signed-in user may encrypt and decrypt with
-- their own key; anon gets nothing, and neither does the service role, which
-- has no user (the reminder job gets its own path in M6).
revoke all on function public.pii_key() from public, anon, authenticated, service_role;

revoke all on function public.pii_encrypt(text) from public, anon, service_role;
revoke all on function public.pii_decrypt(bytea) from public, anon, service_role;
grant execute on function public.pii_encrypt(text) to authenticated;
grant execute on function public.pii_decrypt(bytea) to authenticated;

-- Only the auth.users trigger calls it.
revoke all on function public.handle_new_user() from public, anon, authenticated, service_role;
