-- Service role only. RLS is enabled and forced with no policy, and the API
-- roles lose every table grant.
alter table public.account_deletions enable row level security;
alter table public.account_deletions force row level security;
revoke all on table public.account_deletions from anon, authenticated;

-- Postgres grants EXECUTE to PUBLIC by default and Supabase adds the API roles:
-- take all three away. The delete-account function calls delete_account with
-- the service role; the operator runs delete_account_by_email as postgres (or
-- with the service role).
revoke all on function public.delete_account(uuid, text, timestamptz) from public, anon, authenticated;
revoke all on function public.delete_account_by_email(text, timestamptz, text) from public, anon, authenticated;
grant execute on function public.delete_account(uuid, text, timestamptz) to service_role;
grant execute on function public.delete_account_by_email(text, timestamptz, text) to service_role;
