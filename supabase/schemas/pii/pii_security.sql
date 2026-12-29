-- Postgres grants EXECUTE to PUBLIC by default and Supabase adds the API roles.
-- The keys themselves are reachable by nobody but the owner (the security-definer
-- functions run as the owner); a signed-in user may encrypt and decrypt with
-- their own key; anon gets nothing. The service role has no user, so it gets
-- only the *_for functions, which name one (the server's jobs).
revoke all on function public.pii_key() from public, anon, authenticated, service_role;

revoke all on function public.pii_encrypt(text) from public, anon, service_role;
revoke all on function public.pii_decrypt(bytea) from public, anon, service_role;
grant execute on function public.pii_encrypt(text) to authenticated;
grant execute on function public.pii_decrypt(bytea) to authenticated;

revoke all on function public.pii_key_for(uuid) from public, anon, authenticated, service_role;

revoke all on function public.pii_encrypt_for(uuid, text) from public, anon, authenticated;
revoke all on function public.pii_decrypt_for(uuid, bytea) from public, anon, authenticated;
grant execute on function public.pii_encrypt_for(uuid, text) to service_role;
grant execute on function public.pii_decrypt_for(uuid, bytea) to service_role;

-- Only the auth.users trigger calls it.
revoke all on function public.handle_new_user() from public, anon, authenticated, service_role;
