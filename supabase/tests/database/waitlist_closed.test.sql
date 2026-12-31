-- pgTAP tests for supabase/migrations/*_waitlist_closed.sql. Run with `supabase test db`.
-- now() is one instant for the whole transaction, so "today" here and in
-- waitlist_signup() cannot differ.
begin;

select plan(21);

delete from public.waitlist_signups;
delete from public.waitlist_opt_outs;
delete from public.rate_limits;
delete from public.waitlist_launch;
-- The tests below need launch dates the check refuses today.
alter table public.waitlist_launch drop constraint waitlist_launch_not_too_early;

-- Sets the launch date to today in Warsaw, plus p_days.
create function pg_temp.launch(p_days integer) returns void language sql as $$
  insert into public.waitlist_launch (launched_on)
  values ((now() at time zone 'Europe/Warsaw')::date + p_days)
  on conflict (id) do update set launched_on = excluded.launched_on;
$$;

-- S330: no launch date, or one still to come.
set local role service_role;
create temporary table result (step text primary key, body jsonb) on commit drop;
insert into result values ('open', public.waitlist_signup(p_email => 'open@example.com'));
reset role;
select pg_temp.launch(1);
set local role service_role;
insert into result values ('tomorrow', public.waitlist_signup(p_email => 'tomorrow@example.com'));

select is((select body ->> 'status' from result where step = 'open'), 'created', 'no launch date: created');
select ok((select body ->> 'promo_code' is not null from result where step = 'open'), 'with a code');
select is((select body ->> 'status' from result where step = 'tomorrow'), 'created', 'launch tomorrow: created');
select ok((select body ->> 'promo_code' is not null from result where step = 'tomorrow'), 'with a code');
reset role;

-- S331: the five kinds of address. 'new@' is in neither table, 'purged@' only
-- as a hash. Known rows are past the mail throttle, so an open list would write.
delete from public.waitlist_launch;
delete from public.waitlist_signups;
insert into public.waitlist_signups (email, confirm_token, unsubscribe_token, promo_code, confirmed_at, unsubscribed_at)
values
  ('pending@example.com', 'closed-confirm', 'closed-1', 'REWI-0000-0001', null, null),
  ('confirmed@example.com', null, 'closed-2', 'REWI-0000-0002', now(), null),
  ('unsubscribed@example.com', null, 'closed-3', 'REWI-0000-0003', now(), now());
update public.waitlist_signups set signup_mailed_at = now() - interval '16 minutes';
insert into public.waitlist_opt_outs (email_hash) values (public.waitlist_email_hash('purged@example.com'));

create function pg_temp.snapshot() returns jsonb language sql as $$
  select jsonb_build_object(
    'signups', (select jsonb_agg(to_jsonb(s) order by s.email) from public.waitlist_signups s),
    'opt_outs', (select jsonb_agg(to_jsonb(o) order by o.email_hash) from public.waitlist_opt_outs o)
  );
$$;
create temporary table before on commit drop as select pg_temp.snapshot() as body;
grant all on before to service_role;

create function pg_temp.join_all() returns setof text language sql as $$
  select is(
    public.waitlist_signup(p_email => kind || '@example.com', p_phone => '+48601234567', p_consent => true),
    '{"status": "closed", "mail": null, "promo_code": null, "confirm_token": null, "unsubscribe_token": null}'::jsonb,
    kind || ': closed'
  )
  from unnest(array['new', 'pending', 'confirmed', 'unsubscribed', 'purged']) kind;
$$;

select pg_temp.launch(0);
set local role service_role;
select pg_temp.join_all();
reset role;
select is(pg_temp.snapshot(), (select body from before), 'launch today: nothing is written');

select pg_temp.launch(-1);
set local role service_role;
select pg_temp.join_all();
reset role;
select is(pg_temp.snapshot(), (select body from before), 'launch yesterday: nothing is written');

-- S332: a link issued before the launch, then everything that stays open.
delete from public.waitlist_signups;
delete from public.waitlist_launch;
insert into auth.users (id, email) values ('00000000-0000-4000-8000-000000000190', 'redeemer@example.com');
set local role service_role;
insert into result values ('early', public.waitlist_signup(p_email => 'early@example.com'));
reset role;
select pg_temp.launch(-1);
set local role service_role;

select ok(public.waitlist_confirm((select body ->> 'confirm_token' from result where step = 'early')), 'the earlier link confirms');
select is(
  (select email from public.waitlist_claim_launch_mail()),
  'early@example.com',
  'the launch mail goes to that address'
);
select is(
  public.redeem_promo(
    '00000000-0000-4000-8000-000000000190',
    (select body ->> 'promo_code' from result where step = 'early')
  ) ->> 'status',
  'redeemed',
  'its code is paid out'
);
select ok(
  public.waitlist_unsubscribe((select body ->> 'unsubscribe_token' from result where step = 'early')),
  'and it can unsubscribe'
);
reset role;

-- now() is fixed, so no date above can tell Warsaw from UTC: check the source.
select ok(
  pg_get_functiondef('public.waitlist_signup(text, text, text, jsonb, text, boolean)'::regprocedure)
    like '%now() at time zone ''Europe/Warsaw''%',
  'today is the date in Europe/Warsaw'
);

select * from finish();
rollback;
