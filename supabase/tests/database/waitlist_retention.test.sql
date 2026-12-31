-- pgTAP tests for supabase/migrations/*_waitlist_retention.sql and *_waitlist_launch.sql. Run with
-- `supabase test db`.
begin;

select plan(33);

select ok(
  (select bool_and(relrowsecurity and relforcerowsecurity) from pg_class
   where oid in ('public.waitlist_opt_outs'::regclass, 'public.waitlist_opt_out_key'::regclass)),
  'RLS is enabled and forced on both new tables'
);
select ok(
  not has_table_privilege('anon', 'public.waitlist_opt_outs', 'select')
    and not has_table_privilege('authenticated', 'public.waitlist_opt_out_key', 'select'),
  'the API roles cannot read the opt-outs or the key'
);
select ok(
  not has_function_privilege('anon', 'public.waitlist_purge()', 'execute')
    and not has_function_privilege('service_role', 'public.waitlist_purge()', 'execute'),
  'only cron runs the purge'
);
select is(
  (select schedule from cron.job where jobname = 'waitlist-purge'),
  '30 2 * * *',
  'the purge runs daily'
);

delete from public.waitlist_signups;
delete from public.waitlist_opt_outs;
delete from public.rate_limits;
delete from public.waitlist_launch;

-- S210: the launch date. Runs first, while the date check is still there.
select ok(
  (select relrowsecurity and relforcerowsecurity from pg_class where oid = 'public.waitlist_launch'::regclass)
    and not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'waitlist_launch'),
  'RLS is enabled and forced on the launch date, with no policy'
);
select throws_ok(
  $$ insert into public.waitlist_launch (launched_on) values ('2026-12-31') $$,
  '23514', null, 'a date before 2027 is refused'
);
select lives_ok(
  $$ insert into public.waitlist_launch (launched_on) values ('2027-01-01') $$,
  '2027-01-01 is accepted'
);
select throws_ok(
  $$ insert into public.waitlist_launch (launched_on) values ('2027-02-01') $$,
  '23505', null, 'there is at most one row'
);
set local role anon;
select throws_ok('select * from public.waitlist_launch', '42501', null, 'anon cannot read the launch date');
set local role authenticated;
select throws_ok('select * from public.waitlist_launch', '42501', null, 'authenticated cannot read it');
set local role service_role;
select is((select launched_on from public.waitlist_launch), date '2027-01-01', 'the service role reads it');
reset role;
select ok(
  not has_table_privilege('service_role', 'public.waitlist_launch', 'insert')
    and not has_table_privilege('service_role', 'public.waitlist_launch', 'update')
    and not has_table_privilege('service_role', 'public.waitlist_launch', 'delete')
    and not has_table_privilege('service_role', 'public.waitlist_launch', 'truncate'),
  'the service role cannot write it'
);

delete from public.waitlist_launch;
-- The tests below need launch dates 12 months ago, which the check refuses today.
alter table public.waitlist_launch drop constraint waitlist_launch_not_too_early;

set local role service_role;
select public.waitlist_signup(p_email => 'gone@example.com');
select public.waitlist_signup(p_email => 'recent@example.com');
select public.waitlist_signup(p_email => 'stays@example.com');
reset role;

update public.waitlist_signups set unsubscribed_at = now() - interval '31 days' where email = 'gone@example.com';
update public.waitlist_signups set unsubscribed_at = now() - interval '29 days' where email = 'recent@example.com';
insert into public.rate_limits (key, window_start) values
  ('old', now() - interval '25 hours'),
  ('new', now() - interval '1 hour');

select public.waitlist_purge();

select is(
  (select array_agg(email order by email) from public.waitlist_signups),
  array['recent@example.com', 'stays@example.com'],
  'only a row unsubscribed more than 30 days ago is deleted'
);
select is((select count(*)::int from public.waitlist_opt_outs), 1, 'the purged address leaves one opt-out record');
select is(
  (select email_hash from public.waitlist_opt_outs),
  public.waitlist_email_hash('gone@example.com'),
  'the record is the keyed hash of the address'
);
select isnt(
  public.waitlist_email_hash('gone@example.com'),
  extensions.digest('gone@example.com', 'sha256'),
  'the hash is keyed, not a plain SHA-256'
);
select is(
  (select array_agg(key) from public.rate_limits),
  array['new'],
  'rate-limit windows older than a day are deleted'
);

select public.waitlist_purge();
select is((select count(*)::int from public.waitlist_opt_outs), 1, 'a second run changes nothing');

-- The purged address is typed into the form again.
set local role service_role;
create temporary table result (step text primary key, body jsonb) on commit drop;
insert into result values ('back', public.waitlist_signup(p_email => ' GONE@example.com '));
insert into result values ('fresh', public.waitlist_signup(p_email => 'fresh@example.com'));

select is((select body ->> 'status' from result where step = 'back'), 'resubscribed', 'a purged address comes back as a re-subscription');
select ok(
  (select unsubscribed_at is not null and confirmed_at is null from public.waitlist_signups where email = 'gone@example.com'),
  'the opt-out holds until the new link is used'
);
select is((select body ->> 'status' from result where step = 'fresh'), 'created', 'a new address is still created');

select ok(public.waitlist_confirm((select body ->> 'confirm_token' from result where step = 'back')), 'the new link confirms');
reset role;
select ok(
  (select unsubscribed_at is null from public.waitlist_signups where email = 'gone@example.com')
    and not exists (select 1 from public.waitlist_opt_outs),
  'confirming opts the address in again and ends its opt-out record'
);

-- S207 to S209: the list after the launch. now() is one instant for the whole
-- transaction, so "today" here and in waitlist_purge() cannot differ.
create function pg_temp.today() returns date language sql as $$
  select (now() at time zone 'Europe/Warsaw')::date;
$$;

select is(
  (date '2028-02-29' + interval '12 months')::date,
  date '2029-02-28',
  '12 months after 29 February is 28 February'
);

delete from public.waitlist_signups;
insert into auth.users (id, email) values ('00000000-0000-4000-8000-000000000129', 'redeemer@example.com');
insert into public.waitlist_signups (email, unsubscribe_token, promo_code, confirmed_at, unsubscribed_at, redeemed_at, redeemed_by)
values
  ('confirmed@example.com', 'launch-1', 'REWI-0000-0001', now(), null, null, null),
  ('pending@example.com', 'launch-2', 'REWI-0000-0002', null, null, null, null),
  ('used@example.com', 'launch-3', 'REWI-0000-0003', now(), null, now(), '00000000-0000-4000-8000-000000000129'),
  ('yesterday@example.com', 'launch-4', 'REWI-0000-0004', now(), now() - interval '1 day', null, null),
  ('old@example.com', 'launch-5', 'REWI-0000-0005', now(), now() - interval '31 days', null, null);
insert into public.promo_redemptions (user_id) values ('00000000-0000-4000-8000-000000000129');

-- The earliest launch date whose 12 months are not over yet. Not "today - 12
-- months + 1 day", which misfires on 28 February after a leap year.
insert into public.waitlist_launch (launched_on)
select min(d)::date
from generate_series(pg_temp.today() - 400, pg_temp.today()::timestamp, interval '1 day') d
where (d + interval '12 months')::date > pg_temp.today();
select public.waitlist_purge();

select is(
  (select array_agg(email order by email) from public.waitlist_signups),
  array['confirmed@example.com', 'pending@example.com', 'used@example.com', 'yesterday@example.com'],
  'the day before the 12 months are over, only the 30-day rule deletes'
);

update public.waitlist_launch set launched_on = (pg_temp.today() - interval '12 months')::date;
select public.waitlist_purge();

select is((select count(*)::int from public.waitlist_signups), 0, '12 months after the launch no row is left');
select is((select count(*)::int from public.promo_redemptions), 1, 'the redemption stays');
select set_eq(
  'select email_hash from public.waitlist_opt_outs',
  $$ select public.waitlist_email_hash(e) from unnest(array['yesterday@example.com', 'old@example.com']) e $$,
  'only the unsubscribed addresses leave a hash'
);

select public.waitlist_purge();
select is(
  (select array[
    (select count(*) from public.waitlist_signups),
    (select count(*) from public.waitlist_opt_outs),
    (select count(*) from public.promo_redemptions)
  ]),
  array[0, 2, 1]::bigint[],
  'a second run after the launch changes nothing'
);

-- S211: an address that had unsubscribed is typed into the form again.
set local role service_role;
insert into result values ('again', public.waitlist_signup(p_email => 'yesterday@example.com'));
select is((select body ->> 'status' from result where step = 'again'), 'resubscribed', 'it comes back as a re-subscription');
select ok(
  (select unsubscribed_at is not null from public.waitlist_signups where email = 'yesterday@example.com')
    and exists (
      select 1 from public.waitlist_opt_outs
      where email_hash = public.waitlist_email_hash('yesterday@example.com')
    ),
  'the opt-out holds before the new link is used'
);
select ok(public.waitlist_confirm((select body ->> 'confirm_token' from result where step = 'again')), 'the new link confirms');
select ok(
  (select unsubscribed_at is null from public.waitlist_signups where email = 'yesterday@example.com')
    and not exists (
      select 1 from public.waitlist_opt_outs
      where email_hash = public.waitlist_email_hash('yesterday@example.com')
    ),
  'and ends the opt-out'
);
reset role;

select * from finish();
rollback;
