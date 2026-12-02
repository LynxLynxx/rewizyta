-- RLS is enabled and forced with no policy and the API roles have no grants on
-- the table; only keepalive() (security definer) writes it.
alter table public.keepalive enable row level security;
alter table public.keepalive force row level security;
revoke all on table public.keepalive from anon, authenticated;

-- Exposed to anon on purpose: it reveals nothing.
revoke all on function public.keepalive() from public;
grant execute on function public.keepalive() to anon, authenticated;
