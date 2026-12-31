-- Service role only. RLS is enabled and forced with no policy, and the API
-- roles lose every table grant.
alter table public.waitlist_signups enable row level security;
alter table public.waitlist_signups force row level security;
revoke all on table public.waitlist_signups from anon, authenticated;

alter table public.promo_redemptions enable row level security;
alter table public.promo_redemptions force row level security;
revoke all on table public.promo_redemptions from anon, authenticated;

alter table public.rate_limits enable row level security;
alter table public.rate_limits force row level security;
revoke all on table public.rate_limits from anon, authenticated;

alter table public.waitlist_opt_out_key enable row level security;
alter table public.waitlist_opt_out_key force row level security;
revoke all on table public.waitlist_opt_out_key from anon, authenticated;

alter table public.waitlist_opt_outs enable row level security;
alter table public.waitlist_opt_outs force row level security;
revoke all on table public.waitlist_opt_outs from anon, authenticated;

-- Only the owner writes the launch date, so the service role loses its default
-- grants too and gets read back.
alter table public.waitlist_launch enable row level security;
alter table public.waitlist_launch force row level security;
revoke all on table public.waitlist_launch from anon, authenticated, service_role;
grant select on table public.waitlist_launch to service_role;

-- Postgres grants EXECUTE to PUBLIC by default and Supabase adds anon and
-- authenticated, so take all three away and give it to the service role.
revoke all on function public.waitlist_random_token() from public, anon, authenticated;
revoke all on function public.waitlist_promo_code() from public, anon, authenticated;
revoke all on function public.waitlist_email_hash(text) from public, anon, authenticated;
revoke all on function public.waitlist_signup(text, text, text, jsonb, text, boolean) from public, anon, authenticated;
revoke all on function public.waitlist_confirm(text) from public, anon, authenticated;
revoke all on function public.waitlist_unsubscribe(text) from public, anon, authenticated;
revoke all on function public.rate_limit_hit(text, integer, interval) from public, anon, authenticated;
revoke all on function public.waitlist_claim_launch_mail() from public, anon, authenticated;
revoke all on function public.waitlist_release_launch_mail(uuid) from public, anon, authenticated;
revoke all on function public.redeem_promo(uuid, text) from public, anon, authenticated;

grant execute on function public.waitlist_random_token() to service_role;
grant execute on function public.waitlist_promo_code() to service_role;
grant execute on function public.waitlist_email_hash(text) to service_role;
grant execute on function public.waitlist_signup(text, text, text, jsonb, text, boolean) to service_role;
grant execute on function public.waitlist_confirm(text) to service_role;
grant execute on function public.waitlist_unsubscribe(text) to service_role;
grant execute on function public.rate_limit_hit(text, integer, interval) to service_role;
grant execute on function public.waitlist_claim_launch_mail() to service_role;
grant execute on function public.waitlist_release_launch_mail(uuid) to service_role;
grant execute on function public.redeem_promo(uuid, text) to service_role;

-- The purge runs only from cron (as postgres), so not even the service role
-- may call it.
revoke all on function public.waitlist_purge() from public, anon, authenticated, service_role;
