-- pgTAP tests for the reminder trial and for what claim_due_sms checks before a
-- message goes out. Run with `supabase test db`. Everything runs in one
-- transaction, so now() is constant. The claim sees every account, so each
-- scenario starts with no reminders and sets the dates it relies on.
--
-- A reminder here is due 2027-01-14 with offset 30: its day is 2026-12-15.
begin;

select plan(33);

-- Start from no reminders whatever the local database holds; rolled back at the end.
delete from public.reminders;

-- The sign-up trigger gives each account a data key and a profile.
insert into auth.users (id, email)
select ('e1000000-0000-4000-8000-00000000000' || n)::uuid, 'trial' || n || '@example.com'
from generate_series(1, 4) n;

create function pg_temp.account(n int) returns uuid language sql immutable as $$
  select ('e1000000-0000-4000-8000-00000000000' || n)::uuid;
$$;
-- Client n, its equipment n and reminder n share the number.
create function pg_temp.client_id(n int) returns uuid language sql immutable as $$
  select ('c1100000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;
create function pg_temp.rid(n int) returns uuid language sql immutable as $$
  select ('91100000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;

-- One service type and one client for the history per account (id = the account's).
insert into public.service_types (id, user_id, cycle_months, template_key, sort_order, is_archived)
select pg_temp.account(n), pg_temp.account(n), 12, 'chimney_inspection', 0, false from generate_series(1, 4) n;
insert into public.clients (id, user_id, name)
select pg_temp.account(n), pg_temp.account(n), '\x00'::bytea from generate_series(1, 4) n;

-- A pending reminder with its own live client and equipment due on its due_on.
create function pg_temp.reminder(n int, p_account int default 1, p_send timestamptz default now(),
  p_updated timestamptz default now(), p_phone text default '+48601234567', p_body text default 'Tekst')
returns void language sql as $$
  insert into public.clients (id, user_id, name, phone)
  values (pg_temp.client_id(n), pg_temp.account(p_account),
    public.pii_encrypt_for(pg_temp.account(p_account), 'Klient ' || n),
    public.pii_encrypt_for(pg_temp.account(p_account), p_phone));
  insert into public.equipment (id, user_id, client_id, service_type_id, next_due_at)
  values (gen_random_uuid(), pg_temp.account(p_account), pg_temp.client_id(n), pg_temp.account(p_account),
    '2027-01-14');
  insert into public.reminders (id, user_id, client_id, kind, due_on, offset_days, send_at, phone, body, updated_at)
  values (pg_temp.rid(n), pg_temp.account(p_account), pg_temp.client_id(n), 'due', '2027-01-14', 30, p_send,
    public.pii_encrypt_for(pg_temp.account(p_account), p_phone),
    public.pii_encrypt_for(pg_temp.account(p_account), p_body), p_updated);
$$;

-- p_count messages already handled, never decrypted.
create function pg_temp.history(p_account int, p_count int, p_status text, p_sent timestamptz,
  p_kind text default 'manual')
returns void language sql as $$
  insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, status, sent_at)
  select gen_random_uuid(), pg_temp.account(p_account), pg_temp.account(p_account), p_kind, now(),
    '\x00'::bytea, '\x00'::bytea, p_status, p_sent
  from generate_series(1, p_count);
$$;
create function pg_temp.month_start() returns timestamptz language sql stable as $$
  select date_trunc('month', now(), 'Europe/Warsaw');
$$;

create function pg_temp.day_start() returns timestamptz language sql stable as $$
  select date_trunc('day', now(), 'Europe/Warsaw');
$$;

-- S153, called below.
create function pg_temp.month_limit() returns setof text language plpgsql as $f$
begin
  return next results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(31)) $$,
    'S153: 299 this month: claimed');
  return next is_empty($$ select * from public.claim_due_sms(true) $$, 'S153: 300 this month: not claimed');
  return next is(
    (select status from public.reminders where id = pg_temp.rid(32)), 'pending',
    'S153: and the row stays pending'
  );
  perform public.finish_due_sms(pg_temp.rid(31), null, 'refused');
  return next results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(32)) $$,
    'S153: a message the gateway refused frees its place');
end;
$f$;

create function pg_temp.paid(p_account int, p_until date) returns void language sql as $$
  update public.profiles set paid_until = p_until where user_id = pg_temp.account(p_account);
$$;

-- ---------------------------------------------------------------------------
-- S150: the trial
-- ---------------------------------------------------------------------------

select is(
  (select paid_until from public.profiles where user_id = pg_temp.account(1)),
  (now() at time zone 'Europe/Warsaw')::date + 30,
  'S150: a new account is paid until 30 days after today in Europe/Warsaw'
);

-- ---------------------------------------------------------------------------
-- S157: who may claim, and a claim without the argument
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege(r, 'public.claim_due_sms(boolean)', 'execute'),
  format('S157: %s may not execute claim_due_sms', r)
)
from unnest(array['anon', 'authenticated']) r;
select is(
  (select count(*)::int from pg_proc where proname = 'claim_due_sms' and pronamespace = 'public'::regnamespace),
  1, 'S157: only one claim_due_sms exists'
);
select matches(
  (select indexdef from pg_indexes where schemaname = 'public' and indexname = 'reminders_user_id_sent_at_idx'),
  '\(user_id, sent_at\) WHERE \(sent_at IS NOT NULL\)',
  'the month''s count has its partial index'
);

select pg_temp.paid(1, '2026-12-14');
select pg_temp.reminder(1);
set local role service_role;
select is_empty($$ select * from public.claim_due_sms() $$, 'S157: without the argument, an expired account waits');
select is_empty($$ select * from public.claim_due_sms(null) $$, 'a null argument is limited too');
reset role;

delete from public.reminders;
select pg_temp.paid(1, '2027-12-31');
select pg_temp.reminder(2, p_phone => '+4930123456');
set local role service_role;
select is_empty($$ select * from public.claim_due_sms() $$, 'S157: without the argument, a foreign number is refused');
select is((select error from public.reminders), 'unsupported_number', 'S157: as with true');
reset role;

-- ---------------------------------------------------------------------------
-- S151: the last paid day is the reminder's day
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(1, '2026-12-14');
select pg_temp.reminder(11);

set local role service_role;
select is_empty($$ select * from public.claim_due_sms(true) $$, 'S151: paid until the day before: not claimed');
reset role;
select pg_temp.paid(1, null);
set local role service_role;
select is_empty($$ select * from public.claim_due_sms(true) $$, 'S151: no date: not claimed');
select is((select status from public.reminders), 'pending', 'S151: and the row stays pending');
reset role;
select pg_temp.paid(1, '2026-12-15');
set local role service_role;
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(11)) $$,
  'S151: paid until the reminder''s day: claimed');
reset role;

-- ---------------------------------------------------------------------------
-- S152: a new date in time, or expired
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(1, '2026-12-14');
select pg_temp.reminder(21, p_send => now() - interval '11 hours');
select pg_temp.reminder(22, p_send => now() - interval '12 hours');

set local role service_role;
select is_empty($$ select * from public.claim_due_sms(true) $$, 'S152: not claimed while expired');
select public.settle_due_sms();
select results_eq(
  $$ select id, status, error from public.reminders order by id $$,
  $$ values (pg_temp.rid(21), 'pending', null::text), (pg_temp.rid(22), 'failed', 'expired') $$,
  'S152: 12 hours after send_at it is expired, before that it waits'
);
reset role;
select pg_temp.paid(1, '2027-01-31');
set local role service_role;
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(21)) $$,
  'S152: claimed after paid_until moves ahead');
reset role;

-- ---------------------------------------------------------------------------
-- S153: 300 messages a month
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(1, '2027-12-31');
-- 299 that count: manual and due, delivered and not.
select pg_temp.history(1, 296, 'sent', pg_temp.month_start());
select pg_temp.history(1, 1, 'delivered', pg_temp.month_start(), 'due');
select pg_temp.history(1, 1, 'failed', pg_temp.month_start(), 'due');
select pg_temp.history(1, 1, 'sent', now(), 'appointment');
-- Not counted: refused by the gateway, and sent in the last second of last month.
select pg_temp.history(1, 5, 'failed', null);
select pg_temp.history(1, 5, 'sent', pg_temp.month_start() - interval '1 second');
select pg_temp.reminder(31, p_updated => now() - interval '1 hour');
select pg_temp.reminder(32);

set local role service_role;
-- On the first of a month every message of the month is also one of today, so
-- the daily limit answers first.
select case when pg_temp.day_start() = pg_temp.month_start() then skip('S153: needs a day after the first', 4)
else (
  select string_agg(line, E'\n' order by n) from pg_temp.month_limit() with ordinality t(line, n)
) end;
reset role;

-- ---------------------------------------------------------------------------
-- S417: 50 messages a day, in Warsaw
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(2, '2027-12-31');
-- 49 that count: from the first moment of the day, of any kind and status.
select pg_temp.history(1, 47, 'sent', pg_temp.day_start());
select pg_temp.history(1, 1, 'delivered', pg_temp.day_start(), 'due');
select pg_temp.history(1, 1, 'failed', now(), 'due');
-- Not counted: refused by the gateway, and sent in the last second of yesterday.
select pg_temp.history(1, 5, 'failed', null);
select pg_temp.history(1, 50, 'sent', pg_temp.day_start() - interval '1 second');
select pg_temp.reminder(33, p_updated => now() - interval '3 hours');
select pg_temp.reminder(34, p_updated => now() - interval '2 hours');
select pg_temp.reminder(35, 2, p_updated => now() - interval '1 hour');

set local role service_role;
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(33)) $$,
  'S417: 49 today: the 50th is claimed');
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(35)) $$,
  'S417: the 51st is passed over for another account''s');
select is_empty($$ select * from public.claim_due_sms(true) $$, 'S417: and is not claimed later in the run');
select is(
  (select status from public.reminders where id = pg_temp.rid(34)), 'pending',
  'S417: it stays pending'
);
select results_eq($$ select id from public.claim_due_sms(false) $$, $$ values (pg_temp.rid(34)) $$,
  'S417: without billing there is no limit');
reset role;

-- ---------------------------------------------------------------------------
-- S154: a held-back account does not stop the others
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(2, '2026-12-14');
select pg_temp.paid(3, '2027-12-31');
select pg_temp.paid(4, '2027-12-31');
update public.profiles set timezone = 'Mars/Olympus' where user_id = pg_temp.account(4);
select pg_temp.history(3, 300, 'sent', pg_temp.month_start());
select pg_temp.reminder(41, 2, p_updated => now() - interval '2 hours');
select pg_temp.reminder(42, 3, p_updated => now() - interval '1 hour');
select pg_temp.reminder(43, 4);

set local role service_role;
select results_eq(
  $$ select id from public.claim_due_sms(true) union all select id from public.claim_due_sms(true) $$,
  $$ values (pg_temp.rid(43)) $$,
  'S154: an expired and a used-up account do not stop a third, whatever its timezone'
);
reset role;

-- ---------------------------------------------------------------------------
-- S155: Polish numbers and at most three SMS
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(1, '2027-12-31');
select pg_temp.reminder(51, p_updated => now() - interval '6 hours', p_phone => '+4930123456');
select pg_temp.reminder(52, p_updated => now() - interval '5 hours', p_body => repeat('a', 459));
select pg_temp.reminder(53, p_updated => now() - interval '4 hours', p_body => repeat('a', 460));
select pg_temp.reminder(54, p_updated => now() - interval '3 hours', p_body => repeat('a', 200) || 'ą');
select pg_temp.reminder(55, p_updated => now() - interval '2 hours', p_body => repeat('a', 201) || 'ą');
select pg_temp.reminder(56, p_updated => now() - interval '1 hour');

set local role service_role;
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(52)) $$,
  'S155: past the foreign number, 459 plain characters are claimed');
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(54)) $$,
  'S155: past 460 plain, 201 with a Polish letter are claimed');
select results_eq($$ select id from public.claim_due_sms(true) $$, $$ values (pg_temp.rid(56)) $$,
  'S155: past 202 with a Polish letter, the next row');
select results_eq(
  $$ select id, status, error, sent_at from public.reminders where status <> 'sent' order by id $$,
  $$ values (pg_temp.rid(51), 'failed', 'unsupported_number', null::timestamptz),
    (pg_temp.rid(53), 'failed', 'too_long', null), (pg_temp.rid(55), 'failed', 'too_long', null) $$,
  'S155: each refusal is failed with its reason'
);
reset role;

-- ---------------------------------------------------------------------------
-- S418: ^ { } [ ] \ ~ | take two places in a plain text
-- ---------------------------------------------------------------------------

delete from public.reminders;
-- 224 such characters take 448 places. One Polish letter makes every character count once.
select pg_temp.reminder(71, p_body => repeat('^{}[]\~|', 28) || repeat('a', 11));
select pg_temp.reminder(72, p_body => repeat('^{}[]\~|', 28) || repeat('a', 12));
select pg_temp.reminder(73, p_body => repeat('a', 457) || '[');
select pg_temp.reminder(74, p_body => repeat('a', 458) || '[');
select pg_temp.reminder(75, p_body => repeat('[', 200) || 'ą');
select pg_temp.reminder(76, p_body => repeat('[', 201) || 'ą');
select pg_temp.reminder(77, p_body => repeat('|', 230));

set local role service_role;
select set_eq(
  $$ select id from public.claim_due_sms(true) union all select id from public.claim_due_sms(true)
     union all select id from public.claim_due_sms(true) union all select id from public.claim_due_sms(true) $$,
  $$ select pg_temp.rid(n) from unnest(array[71, 73, 75]) n $$,
  'S418: texts of exactly three SMS are claimed'
);
select results_eq(
  $$ select id, status, error from public.reminders where status <> 'sent' order by id $$,
  $$ select pg_temp.rid(n), 'failed', 'too_long' from unnest(array[72, 74, 76, 77]) n $$,
  'S418: one place more is too long'
);
reset role;

-- ---------------------------------------------------------------------------
-- S156: without billing
-- ---------------------------------------------------------------------------

delete from public.reminders;
select pg_temp.paid(1, null);
select pg_temp.paid(2, '2026-12-14');
select pg_temp.paid(3, '2027-12-31');
select pg_temp.history(3, 300, 'sent', pg_temp.month_start());
select pg_temp.reminder(61, 1);
select pg_temp.reminder(62, 2);
select pg_temp.reminder(63, 3);
select pg_temp.reminder(64, 1, p_phone => '+4930123456');
select pg_temp.reminder(65, 1, p_body => repeat('a', 460));

set local role service_role;
select set_eq(
  $$ select id from public.claim_due_sms(false) union all select id from public.claim_due_sms(false)
     union all select id from public.claim_due_sms(false) union all select id from public.claim_due_sms(false)
     union all select id from public.claim_due_sms(false) $$,
  $$ select pg_temp.rid(n) from generate_series(61, 65) n $$,
  'S156: no date, expired, a used-up month, a foreign number and a long text are all claimed'
);
reset role;

select * from finish();
rollback;
