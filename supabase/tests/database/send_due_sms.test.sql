-- pgTAP tests for the sending job's functions (settle_due_sms, claim_due_sms,
-- finish_due_sms, release_due_sms) and reminders_due_pending_idx. Run with
-- `supabase test db`. Everything runs in one transaction, so now() is constant.
-- The claim sees every account, so each scenario starts with no reminders.
--
-- Accounts: 1 and 2 are plain (1 has a sender name), 3 has reminders off,
-- 7 a bad timezone.
begin;

select plan(50);

-- Start from no reminders whatever the local database holds; rolled back at the end.
delete from public.reminders;

-- The sign-up trigger gives each account a data key and a profile.
insert into auth.users (id, email)
select ('d8000000-0000-4000-8000-00000000000' || n)::uuid, 'send' || n || '@example.com'
from unnest(array[1, 2, 3, 7]) n;

create function pg_temp.account(n int) returns uuid language sql immutable as $$
  select ('d8000000-0000-4000-8000-00000000000' || n)::uuid;
$$;
-- Client n, its equipment n and reminder n share the number.
create function pg_temp.client_id(n int) returns uuid language sql immutable as $$
  select ('c8000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;
create function pg_temp.rid(n int) returns uuid language sql immutable as $$
  select ('98000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;

update public.profiles set sms_sender_name = 'KOMINIARZ' where user_id = pg_temp.account(1);
update public.profiles set reminders_enabled = false where user_id = pg_temp.account(3);
update public.profiles set timezone = 'Mars/Olympus' where user_id = pg_temp.account(7);

-- One service type per account (id = the account's).
insert into public.service_types (id, user_id, cycle_months, template_key, sort_order, is_archived)
select pg_temp.account(n), pg_temp.account(n), 12, 'chimney_inspection', 0, false from unnest(array[1, 2, 3, 7]) n;

-- A pending reminder with its own live client and equipment due on its due_on.
-- p_key encrypts it with another account's key, which makes it unreadable.
create function pg_temp.reminder(n int, p_account int default 1, p_send timestamptz default now(),
  p_updated timestamptz default now(), p_kind text default 'due', p_key int default null)
returns void language sql as $$
  insert into public.clients (id, user_id, name, phone)
  values (pg_temp.client_id(n), pg_temp.account(p_account),
    public.pii_encrypt_for(pg_temp.account(p_account), 'Klient ' || n),
    public.pii_encrypt_for(pg_temp.account(p_account), '+48601234567'));
  insert into public.equipment (id, user_id, client_id, service_type_id, next_due_at)
  values (gen_random_uuid(), pg_temp.account(p_account), pg_temp.client_id(n), pg_temp.account(p_account),
    '2027-01-14');
  insert into public.reminders (id, user_id, client_id, kind, due_on, offset_days, send_at, phone, body, updated_at)
  values (pg_temp.rid(n), pg_temp.account(p_account), pg_temp.client_id(n), p_kind, '2027-01-14', 30, p_send,
    public.pii_encrypt_for(pg_temp.account(coalesce(p_key, p_account)), '+48601234567'),
    public.pii_encrypt_for(pg_temp.account(coalesce(p_key, p_account)), 'Tekst ' || n), p_updated);
$$;
create function pg_temp.booking(n int, p_starts timestamptz, p_status text default 'planned',
  p_deleted timestamptz default null) returns void language sql as $$
  insert into public.appointments (id, user_id, client_id, starts_at, status, deleted_at)
  values (gen_random_uuid(), pg_temp.account(1), pg_temp.client_id(n), p_starts, p_status, p_deleted);
$$;

-- ---------------------------------------------------------------------------
-- S89: service role only. Asked of the catalogue, as in the other job tests.
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege(r, f, 'execute'),
  format('S89: %s may not execute %s', r, f)
)
from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.settle_due_sms()', 'public.claim_due_sms(boolean)',
    'public.finish_due_sms(uuid, text, text)', 'public.release_due_sms(uuid)']) f;

select is(
  (select count(*)::int from pg_proc
   where oid in ('public.settle_due_sms()'::regprocedure, 'public.claim_due_sms(boolean)'::regprocedure,
       'public.finish_due_sms(uuid, text, text)'::regprocedure, 'public.release_due_sms(uuid)'::regprocedure)
     and not prosecdef and proconfig = array['search_path=""']),
  4,
  'all four are security invoker with an empty search_path'
);
-- S83: one pgTAP transaction cannot race two callers, so the lock is asked of the source.
select matches(
  (select prosrc from pg_proc where oid = 'public.claim_due_sms(boolean)'::regprocedure),
  'for update of r skip locked',
  'S83: the claim skips a row another run has locked'
);
select matches(
  (select indexdef from pg_indexes where schemaname = 'public' and indexname = 'reminders_due_pending_idx'),
  '\(updated_at, id\) WHERE .*due.*pending',
  'the queue has its partial index'
);

-- ---------------------------------------------------------------------------
-- S81: claim and finish
-- ---------------------------------------------------------------------------

select pg_temp.reminder(1);

set local role service_role;
select results_eq(
  $$ select * from public.claim_due_sms() $$,
  $$ values (pg_temp.rid(1), pg_temp.account(1), '+48601234567', 'Tekst 1', 'KOMINIARZ') $$,
  'S81: the claimed row comes back decrypted, with the sender name'
);
select results_eq(
  $$ select status, sent_at, provider_message_id from public.reminders $$,
  $$ values ('sent', now(), null::text) $$,
  'S81: and is sent, with no gateway id yet'
);
select is_empty($$ select * from public.claim_due_sms() $$, 'S81: the second claim returns none');
select public.finish_due_sms(pg_temp.rid(1), 'msg-1', null);
select results_eq(
  $$ select status, sent_at, provider_message_id, error from public.reminders $$,
  $$ values ('sent', now(), 'msg-1', null::text) $$,
  'S81: finish stores the gateway id'
);

-- A delivery report that came first (#110) is kept, and nothing late moves the row.
reset role;
update public.reminders set status = 'delivered';
create temporary table delivered on commit drop as select * from public.reminders;
grant select on delivered to service_role;
set local role service_role;
select public.finish_due_sms(pg_temp.rid(1), 'msg-2', null);
select public.finish_due_sms(pg_temp.rid(1), null, 'refused');
select public.release_due_sms(pg_temp.rid(1));
select set_eq(
  $$ select * from public.reminders $$,
  $$ select * from delivered $$,
  'a late finish or release on a delivered row changes nothing'
);
reset role;

-- A final error: failed, not sent; only for a sent row without an id.
delete from public.reminders;
select pg_temp.reminder(2);
set local role service_role;
select public.finish_due_sms(pg_temp.rid(2), null, 'refused');
select results_eq(
  $$ select status, error from public.reminders $$,
  $$ values ('pending', null::text) $$,
  'finish with an error leaves a pending row alone'
);
select is((select count(*)::int from public.claim_due_sms()), 1, 'claimed');
select public.finish_due_sms(pg_temp.rid(2), null, 'refused');
select results_eq(
  $$ select status, sent_at, provider_message_id, error from public.reminders $$,
  $$ values ('failed', null::timestamptz, null::text, 'refused') $$,
  'finish with an error: failed with it, sent_at null'
);
reset role;

-- ---------------------------------------------------------------------------
-- S82: release, and the order of claims
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(11, p_updated => now() - interval '2 hours');
select pg_temp.reminder(12, p_updated => now() - interval '1 hour');

set local role service_role;
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(11)) $$,
  'the oldest updated_at is claimed first');
select public.release_due_sms(pg_temp.rid(11));
select results_eq(
  $$ select status, sent_at from public.reminders where id = pg_temp.rid(11) $$,
  $$ values ('pending', null::timestamptz) $$,
  'S82: after a release the row is pending'
);
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(12)) $$,
  'S82: a row not tried yet comes before the released one');
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(11)) $$,
  'S82: and the released one is claimed again');
reset role;

-- ---------------------------------------------------------------------------
-- S84, S86: settle
-- ---------------------------------------------------------------------------

delete from public.reminders;
-- 21 deleted client, 22 booking, 23 moved due date, 24 deleted equipment,
-- 25 reminders off: cancelled. 26 to 29 and 30 (bad timezone) stay pending.
select pg_temp.reminder(n) from generate_series(21, 24) n;
select pg_temp.reminder(25, 3);
select pg_temp.reminder(n) from generate_series(26, 29) n;
select pg_temp.reminder(30, 7);
-- S86: manual, deleted client and long overdue: never touched.
select pg_temp.reminder(31, p_send => now() - interval '2 days', p_kind => 'manual');
update public.clients set deleted_at = now() where id in (pg_temp.client_id(21), pg_temp.client_id(31));
-- The first moment of the reminder's day (send_at is 08:00) and the one before.
select pg_temp.booking(22, now() - interval '8 hours');
select pg_temp.booking(26, now() - interval '8 hours 1 minute');
update public.equipment set next_due_at = '2027-02-01' where client_id = pg_temp.client_id(23);
update public.equipment set deleted_at = now() where client_id = pg_temp.client_id(24);
select pg_temp.booking(27, now() + interval '1 day', 'cancelled');
select pg_temp.booking(28, now() + interval '1 day', 'planned', now());

set local role service_role;
select lives_ok($$ select public.settle_due_sms() $$, 'settle runs with an account on a bad timezone');
select results_eq(
  $$ select id from public.reminders where status = 'cancelled' order by id $$,
  $$ select pg_temp.rid(n) from generate_series(21, 25) n $$,
  'S84: deleted client, open booking, moved or deleted equipment, reminders off: cancelled'
);
select results_eq(
  $$ select id from public.reminders where status = 'pending' order by id $$,
  $$ select pg_temp.rid(n) from generate_series(26, 31) n $$,
  'S84, S86: the others stay pending, the manual one included'
);
select results_eq(
  $$ select id from public.claim_due_sms() union all select id from public.claim_due_sms()
     union all select id from public.claim_due_sms() union all select id from public.claim_due_sms()
     union all select id from public.claim_due_sms() union all select id from public.claim_due_sms()
     order by id $$,
  $$ select pg_temp.rid(n) from generate_series(26, 30) n $$,
  'S86: the claims take every pending due row, the bad timezone too, and never the manual one'
);
reset role;

-- ---------------------------------------------------------------------------
-- What the claim checks itself, without a settle
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(41);
select pg_temp.reminder(42);
select pg_temp.reminder(43, 2);
update public.reminders set deleted_at = now() where id = pg_temp.rid(41);
update public.clients set deleted_at = now() where id = pg_temp.client_id(42);
update public.profiles set reminders_enabled = false where user_id = pg_temp.account(2);

set local role service_role;
select is_empty(
  $$ select * from public.claim_due_sms() $$,
  'a soft-deleted reminder, a deleted client and reminders off are not claimed'
);
reset role;
update public.profiles set reminders_enabled = true where user_id = pg_temp.account(2);

-- ---------------------------------------------------------------------------
-- S462: one client with reminders off
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(91);
select pg_temp.reminder(92);
update public.clients set reminders_enabled = false where id = pg_temp.client_id(91);

set local role service_role;
select public.settle_due_sms();
select results_eq(
  $$ select id, status from public.reminders order by id $$,
  $$ values (pg_temp.rid(91), 'cancelled'), (pg_temp.rid(92), 'pending') $$,
  'S462: settle cancels the pending one of a client with reminders off, not of another client'
);
reset role;

-- The claim on its own.
delete from public.reminders;
select pg_temp.reminder(93);
select pg_temp.reminder(94);
update public.clients set reminders_enabled = false where id = pg_temp.client_id(93);

set local role service_role;
select results_eq(
  $$ select id from public.claim_due_sms() union all select id from public.claim_due_sms() $$,
  $$ values (pg_temp.rid(94)) $$,
  'S462: the claim skips a client with reminders off and takes another client of the account'
);
reset role;

-- ---------------------------------------------------------------------------
-- S85: the 12 hours
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(51, p_send => now() - interval '12 hours');
select pg_temp.reminder(52, p_send => now() - interval '11 hours');
select pg_temp.reminder(53, p_send => now() + interval '1 second');

set local role service_role;
select results_eq(
  $$ select id from public.claim_due_sms() union all select id from public.claim_due_sms() $$,
  $$ values (pg_temp.rid(52)) $$,
  'S85: 11 hours late is claimed; 12 hours late and a future one are not'
);
select public.settle_due_sms();
select results_eq(
  $$ select id, status, error from public.reminders order by id $$,
  $$ values (pg_temp.rid(51), 'failed', 'expired'), (pg_temp.rid(52), 'sent', null),
    (pg_temp.rid(53), 'pending', null) $$,
  'S85: 12 hours late is failed with expired, the future one stays pending'
);
reset role;

-- ---------------------------------------------------------------------------
-- S88: an unreadable row
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.reminder(61, p_updated => now() - interval '1 hour', p_key => 2);
select pg_temp.reminder(62);

set local role service_role;
select results_eq($$ select id from public.claim_due_sms() $$, $$ values (pg_temp.rid(62)) $$,
  'S88: the next row is returned');
select results_eq(
  $$ select status, error, sent_at from public.reminders where id = pg_temp.rid(61) $$,
  $$ values ('failed', 'unreadable', null::timestamptz) $$,
  'S88: the unreadable one is failed'
);
reset role;

-- ---------------------------------------------------------------------------
-- S87: a later updated_at, also when the row is ahead of the clock
-- ---------------------------------------------------------------------------

delete from public.reminders;
-- 71 to claim, release and finish; 72 to cancel; 73 to expire; 74 unreadable.
select pg_temp.reminder(71, p_updated => now() + interval '1 day');
select pg_temp.reminder(72, p_updated => now() + interval '1 day');
select pg_temp.reminder(73, p_send => now() - interval '1 day', p_updated => now() + interval '1 day');
select pg_temp.reminder(74, p_updated => now() + interval '1 hour', p_key => 2);
update public.clients set deleted_at = now() where id = pg_temp.client_id(72);

set local role service_role;
select public.settle_due_sms();
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(72)),
  now() + interval '1 day 1 microsecond', 'S87: cancel'
);
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(73)),
  now() + interval '1 day 1 microsecond', 'S87: expire'
);
select is((select count(*)::int from public.claim_due_sms()), 1, 'claim 71, past the unreadable 74');
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(74)),
  now() + interval '1 hour 1 microsecond', 'S87: unreadable'
);
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(71)),
  now() + interval '1 day 1 microsecond', 'S87: claim'
);
select public.release_due_sms(pg_temp.rid(71));
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(71)),
  now() + interval '1 day 2 microseconds', 'S87: release'
);
select is((select count(*)::int from public.claim_due_sms()), 1, 'claim 71 again');
select public.finish_due_sms(pg_temp.rid(71), 'msg-71', null);
select is(
  (select updated_at from public.reminders where id = pg_temp.rid(71)),
  now() + interval '1 day 4 microseconds', 'S87: finish with an id'
);
reset role;

delete from public.reminders;
select pg_temp.reminder(75);
set local role service_role;
select is((select count(*)::int from public.claim_due_sms()), 1, 'claim 75');
select is(
  (select updated_at from public.reminders), now() + interval '1 microsecond',
  'S87: a row level with the clock still gets a later one'
);
select public.finish_due_sms(pg_temp.rid(75), null, 'refused');
select is(
  (select updated_at from public.reminders), now() + interval '2 microseconds', 'S87: finish with an error'
);
reset role;

delete from public.reminders;
select pg_temp.reminder(76);
set local role service_role;
select is((select count(*)::int from public.claim_due_sms()), 1, 'claim 76');
reset role;

-- The phone cancels its stale copy, with a later time than the server's.
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"d8000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select is(
  public.sync_push(jsonb_build_object('reminders', jsonb_build_array(jsonb_build_object(
    'id', pg_temp.rid(76), 'status', 'cancelled', 'updated_at', now() + interval '1 hour'
  )))) #>> '{stale,reminders,0,status}',
  'sent',
  'S87: a push that cancels a claimed row comes back as stale'
);
reset role;

-- ---------------------------------------------------------------------------
-- The largest updated_at a phone can push stops no account's run
-- ---------------------------------------------------------------------------

delete from public.reminders;
-- 81 to cancel and 82 to claim on account 1, 83 a normal row on account 2.
select pg_temp.reminder(81, p_updated => '294276-12-31T23:59:59.999999Z');
select pg_temp.reminder(82, p_updated => '294276-12-31T23:59:59.999999Z');
select pg_temp.reminder(83, 2);
update public.clients set deleted_at = now() where id = pg_temp.client_id(81);

set local role service_role;
select lives_ok($$ select public.settle_due_sms() $$, 'settle runs over the largest updated_at');
select results_eq(
  $$ select status from public.reminders where id = pg_temp.rid(81) $$,
  $$ values ('cancelled') $$,
  'and cancels that row'
);
select results_eq(
  $$ select id from public.claim_due_sms() union all select id from public.claim_due_sms() $$,
  $$ values (pg_temp.rid(83)), (pg_temp.rid(82)) $$,
  'the claims take the other account''s row and then the extreme one'
);
reset role;

select * from finish();
rollback;
