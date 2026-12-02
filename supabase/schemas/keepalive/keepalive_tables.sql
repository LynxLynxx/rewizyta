-- keepalive(): the scheduled GitHub workflow calls it so a free-tier project
-- counts as active. It writes a real table: the staging project was paused
-- although an earlier no-op RPC answered 200 twice a week, so a call that
-- touches no table may not count as activity. Safe to leave in place on Pro or
-- self-hosted.

-- One row: when the last ping landed.
create table public.keepalive (
  id boolean primary key default true check (id),
  pinged_at timestamptz not null default now()
);

comment on table public.keepalive is
  'One row: the last keepalive ping. Written only by keepalive(); RLS forced, no policy.';

-- The one row is data, not schema, so it is not declared here (declarative
-- files must not hold data). The migration that creates the table inserts it:
--   insert into public.keepalive default values;
