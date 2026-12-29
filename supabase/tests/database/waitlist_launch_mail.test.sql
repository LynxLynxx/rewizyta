-- pgTAP tests for the launch-mail claims (waitlist_claim_launch_mail and
-- waitlist_release_launch_mail). Run with `supabase test db`. Everything runs
-- in one transaction, so now() is constant.
begin;

select plan(16);

-- Start from an empty table whatever the local database holds; rolled back at the end.
delete from public.waitlist_signups;

-- ---------------------------------------------------------------------------
-- S58: service role only. Asked of the catalogue, because a call by anon would
-- fail on the table grants even if execute were open.
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege('anon', 'public.waitlist_claim_launch_mail()', 'execute'),
  'S58: anon may not execute waitlist_claim_launch_mail'
);
select ok(
  not has_function_privilege('authenticated', 'public.waitlist_claim_launch_mail()', 'execute'),
  'S58: authenticated may not execute waitlist_claim_launch_mail'
);
select ok(
  has_function_privilege('service_role', 'public.waitlist_claim_launch_mail()', 'execute'),
  'S58: service_role may execute waitlist_claim_launch_mail'
);
select ok(
  not has_function_privilege('anon', 'public.waitlist_release_launch_mail(uuid)', 'execute'),
  'S58: anon may not execute waitlist_release_launch_mail'
);
select ok(
  not has_function_privilege('authenticated', 'public.waitlist_release_launch_mail(uuid)', 'execute'),
  'S58: authenticated may not execute waitlist_release_launch_mail'
);
select ok(
  has_function_privilege('service_role', 'public.waitlist_release_launch_mail(uuid)', 'execute'),
  'S58: service_role may execute waitlist_release_launch_mail'
);

-- One pgTAP transaction cannot race two callers, so the lock is asked of the source.
select is(
  (select count(*)::int from pg_proc
   where oid in (
       'public.waitlist_claim_launch_mail()'::regprocedure,
       'public.waitlist_release_launch_mail(uuid)'::regprocedure
     )
     and not prosecdef and proconfig = array['search_path=""']),
  2,
  'both are security invoker with an empty search_path'
);
select matches(
  (select prosrc from pg_proc where oid = 'public.waitlist_claim_launch_mail()'::regprocedure),
  'for update skip locked',
  'the claim skips a row another run has locked'
);

set local role service_role;

-- ---------------------------------------------------------------------------
-- S56: only a confirmed, subscribed, not yet mailed row is handed out, once
-- ---------------------------------------------------------------------------

insert into public.waitlist_signups
  (id, email, promo_code, unsubscribe_token, confirmed_at, unsubscribed_at, last_mailed_at)
values
  ('00000000-0000-0000-0000-000000000001', 'confirmed@example.com', 'CODE-1', 'unsub-1', now(), null, null),
  ('00000000-0000-0000-0000-000000000002', 'unconfirmed@example.com', 'CODE-2', 'unsub-2', null, null, null),
  ('00000000-0000-0000-0000-000000000003', 'unsubscribed@example.com', 'CODE-3', 'unsub-3', now(), now(), null),
  ('00000000-0000-0000-0000-000000000004', 'mailed@example.com', 'CODE-4', 'unsub-4', now(), null, now() - interval '1 day');

select results_eq(
  $$ select * from public.waitlist_claim_launch_mail() $$,
  $$ values ('00000000-0000-0000-0000-000000000001'::uuid, 'confirmed@example.com', 'CODE-1', 'unsub-1') $$,
  'S56: only the confirmed row comes back, with its promo code and unsubscribe token'
);
select results_eq(
  $$ select email from public.waitlist_signups where last_mailed_at = now() $$,
  $$ values ('confirmed@example.com') $$,
  'S56: the claim stamps last_mailed_at on that row only'
);
select is_empty(
  $$ select * from public.waitlist_claim_launch_mail() $$,
  'S56: the second call returns no row'
);

-- ---------------------------------------------------------------------------
-- S57: release
-- ---------------------------------------------------------------------------

select public.waitlist_release_launch_mail('00000000-0000-0000-0000-000000000001');
select results_eq(
  $$ select email from public.waitlist_claim_launch_mail() $$,
  $$ values ('confirmed@example.com') $$,
  'S57: after a release the same address comes back'
);

select public.waitlist_release_launch_mail('00000000-0000-0000-0000-000000000001');
update public.waitlist_signups set unsubscribed_at = now()
where id = '00000000-0000-0000-0000-000000000001';
select is_empty(
  $$ select * from public.waitlist_claim_launch_mail() $$,
  'S57: a row that unsubscribes after the release does not come back'
);

create temporary table before_release on commit drop as select * from public.waitlist_signups;

select lives_ok(
  $$ select public.waitlist_release_launch_mail('00000000-0000-0000-0000-0000000000ff') $$,
  'releasing an unknown id raises nothing'
);
select set_eq(
  $$ select * from public.waitlist_signups $$,
  $$ select * from before_release $$,
  'releasing an unknown id changes nothing'
);

-- ---------------------------------------------------------------------------
-- One row per call, oldest created_at first, then id
-- ---------------------------------------------------------------------------

delete from public.waitlist_signups;

-- Inserted out of order, so neither insertion order nor id alone passes.
insert into public.waitlist_signups (id, email, promo_code, unsubscribe_token, confirmed_at, created_at)
values
  ('00000000-0000-0000-0000-00000000000a', 'newest@example.com', 'CODE-1', 'unsub-1', now(), '2026-01-03Z'),
  ('00000000-0000-0000-0000-00000000000c', 'tie-second@example.com', 'CODE-2', 'unsub-2', now(), '2026-01-02Z'),
  ('00000000-0000-0000-0000-00000000000b', 'tie-first@example.com', 'CODE-3', 'unsub-3', now(), '2026-01-02Z'),
  ('00000000-0000-0000-0000-00000000000d', 'oldest@example.com', 'CODE-4', 'unsub-4', now(), '2026-01-01Z');

create temporary table claimed (call int, email text) on commit drop;

insert into claimed select 1, email from public.waitlist_claim_launch_mail();
insert into claimed select 2, email from public.waitlist_claim_launch_mail();
insert into claimed select 3, email from public.waitlist_claim_launch_mail();
insert into claimed select 4, email from public.waitlist_claim_launch_mail();

select results_eq(
  $$ select call, email from claimed order by call, email $$,
  $$ values
    (1, 'oldest@example.com'),
    (2, 'tie-first@example.com'),
    (3, 'tie-second@example.com'),
    (4, 'newest@example.com') $$,
  'each call returns one row, oldest created_at first, then id'
);

reset role;

select * from finish();
rollback;
