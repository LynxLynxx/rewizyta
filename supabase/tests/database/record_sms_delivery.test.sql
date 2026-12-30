-- pgTAP tests for the delivery webhook's function (record_sms_delivery). Run
-- with `supabase test db`. Everything runs in one transaction, so now() is
-- constant: a sent_at that must be kept is set an hour back.
begin;

select plan(30);

-- Start from no reminders whatever the local database holds; rolled back at the end.
delete from public.reminders;

insert into auth.users (id, email)
values ('d9000000-0000-4000-8000-000000000001', 'delivery@example.com');

create function pg_temp.account() returns uuid language sql immutable as $$
  select 'd9000000-0000-4000-8000-000000000001'::uuid;
$$;
create function pg_temp.rid(n int) returns uuid language sql immutable as $$
  select ('99000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;

-- A due reminder with its own live client.
create function pg_temp.reminder(n int, p_status text default 'sent', p_message_id text default null,
  p_sent timestamptz default now() - interval '1 hour', p_updated timestamptz default now() - interval '1 hour')
returns void language sql as $$
  insert into public.clients (id, user_id, name, phone)
  values (pg_temp.rid(n), pg_temp.account(),
    public.pii_encrypt_for(pg_temp.account(), 'Client ' || n),
    public.pii_encrypt_for(pg_temp.account(), '+48601234567'));
  insert into public.reminders (id, user_id, client_id, kind, due_on, offset_days, send_at, phone, body,
    status, provider_message_id, sent_at, updated_at)
  values (pg_temp.rid(n), pg_temp.account(), pg_temp.rid(n), 'due', '2027-01-14', 30, now(),
    public.pii_encrypt_for(pg_temp.account(), '+48601234567'),
    public.pii_encrypt_for(pg_temp.account(), 'Text ' || n), p_status, p_message_id, p_sent, p_updated);
$$;

-- ---------------------------------------------------------------------------
-- S145: service role only
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege(r, 'public.record_sms_delivery(uuid, text, text)', 'execute'),
  format('S145: %s may not execute record_sms_delivery', r)
)
from unnest(array['anon', 'authenticated']) r;
select ok(
  has_function_privilege('service_role', 'public.record_sms_delivery(uuid, text, text)', 'execute'),
  'S145: the service role may'
);
select ok(
  (select not prosecdef and proconfig = array['search_path=""'] from pg_proc
   where oid = 'public.record_sms_delivery(uuid, text, text)'::regprocedure),
  'security invoker with an empty search_path'
);

-- ---------------------------------------------------------------------------
-- S140: delivered
-- ---------------------------------------------------------------------------

select pg_temp.reminder(1, p_message_id => 'msg-1');
select pg_temp.reminder(2);

set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(1), 'other', null), true, 'S140: a sent row with an id');
select is(public.record_sms_delivery(pg_temp.rid(2), 'msg-2', null), true, 'S140: a sent row without one');
select results_eq(
  $$ select status, provider_message_id, sent_at, error from public.reminders order by id $$,
  $$ values ('delivered', 'msg-1', now() - interval '1 hour', null::text),
    ('delivered', 'msg-2', now() - interval '1 hour', null) $$,
  'S140: delivered; the stored id and sent_at are kept, a missing id is filled'
);
reset role;

create temporary table after_delivery on commit drop as select * from public.reminders;
grant select on after_delivery to service_role;
set local role service_role;
select public.finish_due_sms(pg_temp.rid(2), 'late', null);
select public.finish_due_sms(pg_temp.rid(2), null, 'refused');
select set_eq(
  $$ select * from public.reminders $$,
  $$ select * from after_delivery $$,
  'S140: a later finish_due_sms changes nothing'
);
reset role;

-- ---------------------------------------------------------------------------
-- S141: a failure
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(3);
select pg_temp.reminder(4, 'pending', p_sent => null);

set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', 'smsapi: 406 FAILED'), true, 'S141: from sent');
select is(public.record_sms_delivery(pg_temp.rid(4), null, 'smsapi: 402 EXPIRED'), true, 'S141: from pending');
select results_eq(
  $$ select status, error, sent_at, provider_message_id from public.reminders order by id $$,
  $$ values ('failed', 'smsapi: 406 FAILED', now() - interval '1 hour', 'msg-3'),
    ('failed', 'smsapi: 402 EXPIRED', now(), null::text) $$,
  'S141: failed with the error; sent_at stays, or is filled when null'
);
reset role;

-- ---------------------------------------------------------------------------
-- S142: repeats and order
-- ---------------------------------------------------------------------------

create temporary table after_failure on commit drop as select * from public.reminders;
grant select on after_failure to service_role;
set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', 'smsapi: 406 FAILED'), false,
  'S142: the same failure twice');
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', 'smsapi: 407 REJECTED'), false,
  'S142: a failure never replaces failed');
select set_eq(
  $$ select * from public.reminders $$,
  $$ select * from after_failure $$,
  'S142: and the rows are identical'
);
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', null), true, 'S142: delivered after failed');
select results_eq(
  $$ select status, error from public.reminders where id = pg_temp.rid(3) $$,
  $$ values ('delivered', null::text) $$,
  'S142: gives delivered with no error'
);
reset role;

create temporary table after_redelivery on commit drop as select * from public.reminders;
grant select on after_redelivery to service_role;
set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', null), false, 'S142: delivered twice');
select is(public.record_sms_delivery(pg_temp.rid(3), 'msg-3', 'smsapi: 406 FAILED'), false,
  'S142: a failure after delivered');
select set_eq(
  $$ select * from public.reminders $$,
  $$ select * from after_redelivery $$,
  'S142: the rows are identical, updated_at included'
);
reset role;

delete from public.reminders;
select pg_temp.reminder(5, 'cancelled', p_sent => null);

set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(5), null, 'smsapi: 406 FAILED'), false,
  'a failure never replaces cancelled');
select is(public.record_sms_delivery(pg_temp.rid(5), null, null), true, 'delivered does');
reset role;

-- ---------------------------------------------------------------------------
-- S143: released after a lost answer, then reported as delivered
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(6, 'pending', p_sent => null);

set local role service_role;
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(6)) $$, 'claimed');
select public.release_due_sms(pg_temp.rid(6));
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(6)) $$,
  'S143: a released row is claimable');
select public.release_due_sms(pg_temp.rid(6));
select is(public.record_sms_delivery(pg_temp.rid(6), 'msg-6', null), true, 'S143: reported as delivered');
select results_eq(
  $$ select status, sent_at from public.reminders $$,
  $$ values ('delivered', now()) $$,
  'S143: delivered, with sent_at set'
);
select is_empty($$ select * from public.claim_due_sms() $$, 'S143: and not claimed again');
reset role;

-- ---------------------------------------------------------------------------
-- S144: an unknown id, and a row ahead of the clock
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(7, p_updated => now() + interval '1 day');

create temporary table before_unknown on commit drop as select * from public.reminders;
grant select on before_unknown to service_role;
set local role service_role;
select is(public.record_sms_delivery(pg_temp.rid(999), 'msg', null), false, 'S144: an unknown id gives false');
select set_eq(
  $$ select * from public.reminders $$,
  $$ select * from before_unknown $$,
  'S144: and changes no row'
);
select public.record_sms_delivery(pg_temp.rid(7), null, null);
select is(
  (select updated_at from public.reminders), now() + interval '1 day 1 microsecond',
  'S144: updated_at is later also when the row is ahead of the clock'
);
reset role;

delete from public.reminders;
select pg_temp.reminder(8, p_updated => '294276-12-31T23:59:59.999999Z');
set local role service_role;
select lives_ok($$ select public.record_sms_delivery(pg_temp.rid(8), null, null) $$,
  'a report for a row with the largest updated_at a phone can push does not overflow');
reset role;

select * from finish();
rollback;
