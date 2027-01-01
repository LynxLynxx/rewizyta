-- pgTAP tests for the daily reminder job's functions (due_reminder_accounts,
-- due_reminders_to_create, create_due_reminders) and reminders_due_idx. Run with
-- `supabase test db`. Every call names a fixed p_now.
--
-- Accounts: 1 and 2 have business details, 3 has reminders off, 4 no business
-- name, 5 no business phone, 6 a blank one, 7 an unknown timezone. The main p_now is
-- 2026-12-15 10:00 UTC, so in Europe/Warsaw today is 2026-12-15, the default
-- offsets {30,7} fall on 2027-01-14 and 2026-12-22.
begin;

select plan(45);

-- The sign-up trigger gives each account a data key and a profile.
insert into auth.users (id, email)
select ('d7000000-0000-4000-8000-00000000000' || n)::uuid, 'due' || n || '@example.com'
from generate_series(1, 7) n;

create function pg_temp.account(n int) returns uuid language sql immutable as $$
  select ('d7000000-0000-4000-8000-00000000000' || n)::uuid;
$$;
create function pg_temp.client_id(n int) returns uuid language sql immutable as $$
  select ('c7000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;
create function pg_temp.equipment_id(n int) returns uuid language sql immutable as $$
  select ('e7000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid;
$$;

update public.profiles set
  business_name = 'Firma ' || right(user_id::text, 1),
  phone = public.pii_encrypt_for(user_id, '+48 100 000 00' || right(user_id::text, 1))
where user_id in (select pg_temp.account(n) from generate_series(1, 7) n);
update public.profiles set phone = public.pii_encrypt_for(user_id, '+48601234567')
where user_id = pg_temp.account(1);
update public.profiles set reminders_enabled = false where user_id = pg_temp.account(3);
update public.profiles set business_name = '  ' where user_id = pg_temp.account(4);
update public.profiles set phone = null where user_id = pg_temp.account(5);
update public.profiles set phone = public.pii_encrypt_for(user_id, '  ') where user_id = pg_temp.account(6);
update public.profiles set timezone = 'Mars/Olympus' where user_id = pg_temp.account(7);

-- One service type per account (id = the account's), and a second, later in
-- sort_order, for account 1.
insert into public.service_types (id, user_id, cycle_months, template_key, sort_order, is_archived)
select pg_temp.account(n), pg_temp.account(n), 12, 'chimney_inspection', 0, false from generate_series(1, 7) n;
insert into public.service_types (id, user_id, cycle_months, name, sort_order, is_archived)
values ('57000000-0000-4000-8000-000000000001', pg_temp.account(1), 12, 'Kocioł', 1, true);

create function pg_temp.client(n int, p_account int, p_phone text default '+48601234567',
  p_deleted timestamptz default null) returns void language sql as $$
  insert into public.clients (id, user_id, name, phone, deleted_at)
  values (pg_temp.client_id(n), pg_temp.account(p_account),
    public.pii_encrypt_for(pg_temp.account(p_account), 'Klient ' || n),
    public.pii_encrypt_for(pg_temp.account(p_account), p_phone), p_deleted);
$$;
create function pg_temp.equipment(n int, p_client int, p_account int, p_due date,
  p_type uuid default null, p_deleted timestamptz default null) returns void language sql as $$
  insert into public.equipment (id, user_id, client_id, service_type_id, next_due_at, deleted_at)
  values (pg_temp.equipment_id(n), pg_temp.account(p_account), pg_temp.client_id(p_client),
    coalesce(p_type, pg_temp.account(p_account)), p_due, p_deleted);
$$;
create function pg_temp.booking(p_client int, p_starts timestamptz, p_status text default 'planned',
  p_deleted timestamptz default null) returns void language sql as $$
  insert into public.appointments (id, user_id, client_id, starts_at, status, deleted_at)
  values (gen_random_uuid(), pg_temp.account(1), pg_temp.client_id(p_client), p_starts, p_status, p_deleted);
$$;

-- S69: clients 1-5, one piece of equipment each.
select pg_temp.client(n, 1) from generate_series(1, 5) n;
select pg_temp.equipment(1, 1, 1, '2027-01-14');
select pg_temp.equipment(2, 2, 1, '2026-12-22');
select pg_temp.equipment(3, 3, 1, '2027-01-13');
select pg_temp.equipment(4, 4, 1, '2026-12-01');
select pg_temp.equipment(5, 5, 1, null);
-- S71: client 6 has two services on one date (the later sort_order inserted
-- first), client 7 two dates.
select pg_temp.client(6, 1);
select pg_temp.equipment(61, 6, 1, '2027-01-14', '57000000-0000-4000-8000-000000000001');
select pg_temp.equipment(62, 6, 1, '2027-01-14');
select pg_temp.client(7, 1);
select pg_temp.equipment(71, 7, 1, '2027-01-14');
select pg_temp.equipment(72, 7, 1, '2026-12-22');
-- S73: clients 11-15. Warsaw midnight of 2026-12-15 is 2026-12-14 23:00 UTC.
select pg_temp.client(n, 1), pg_temp.equipment(n, n, 1, '2027-01-14') from generate_series(11, 15) n;
select pg_temp.booking(11, '2026-12-14T23:00:00Z');
select pg_temp.booking(12, '2028-06-01T08:00:00Z');
select pg_temp.booking(13, '2026-12-14T22:59:00Z');
select pg_temp.booking(14, '2026-12-20T08:00:00Z', 'cancelled');
select pg_temp.booking(15, '2026-12-20T08:00:00Z', 'planned', '2026-12-10T08:00:00Z');
-- S74: a deleted client, deleted equipment, no phone, a blank phone.
select pg_temp.client(21, 1, '+48601234567', '2026-12-10T08:00:00Z');
select pg_temp.equipment(21, 21, 1, '2027-01-14');
select pg_temp.client(22, 1);
select pg_temp.equipment(22, 22, 1, '2027-01-14', null, '2026-12-10T08:00:00Z');
select pg_temp.client(23, 1, null);
select pg_temp.equipment(23, 23, 1, '2027-01-14');
select pg_temp.client(24, 1, ' ');
select pg_temp.equipment(24, 24, 1, '2027-01-14');
-- S462: client 25 has reminders off.
select pg_temp.client(25, 1);
select pg_temp.equipment(25, 25, 1, '2027-01-14');
update public.clients set reminders_enabled = false where id = pg_temp.client_id(25);
-- The other accounts, each with something due.
select pg_temp.client(30 + n, n, '+48 100 000 01' || n), pg_temp.equipment(30 + n, 30 + n, n, '2027-01-14')
from generate_series(2, 7) n;
set constraints all immediate;

-- ---------------------------------------------------------------------------
-- S76: service role only
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege(r, f, 'execute'),
  format('S76: %s may not execute %s', r, f)
)
from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.due_reminder_accounts()', 'public.due_reminders_to_create(uuid, timestamptz)',
    'public.create_due_reminders(uuid, jsonb)']) f;

select is(
  (select count(*)::int from pg_proc
   where oid in ('public.due_reminder_accounts()'::regprocedure,
       'public.due_reminders_to_create(uuid, timestamptz)'::regprocedure,
       'public.create_due_reminders(uuid, jsonb)'::regprocedure)
     and not prosecdef and proconfig = array['search_path=""']),
  3,
  'all three are security invoker with an empty search_path'
);

-- What the job sees, asked as the job (the service role) and kept for the
-- assertions, which run as postgres.
set local role service_role;
select set_config('test.accounts', public.due_reminder_accounts()::text, true);
select set_config('test.due', public.due_reminders_to_create(
  'd7000000-0000-4000-8000-000000000001', '2026-12-15T10:00:00Z')::text, true);
reset role;

create temporary table due on commit drop as
select * from jsonb_to_recordset(current_setting('test.due')::jsonb) as d(
  client_id uuid, due_on date, offset_days int, send_at timestamptz, equipment_id uuid, template text,
  client_name text, client_phone text, business_name text, business_phone text, services jsonb);

-- ---------------------------------------------------------------------------
-- S72: the account list
-- ---------------------------------------------------------------------------

select ok(
  pg_temp.account(1) = any (current_setting('test.accounts')::uuid[]),
  'S72: reminders on with a business name and phone: listed'
);
select ok(
  not current_setting('test.accounts')::uuid[] && array[pg_temp.account(3), pg_temp.account(4), pg_temp.account(5)],
  'S72: reminders off, no business name, no business phone: not listed'
);
select is(
  public.due_reminders_to_create(pg_temp.account(n), '2026-12-15T10:00:00Z'),
  '[]'::jsonb,
  format('account %s gets nothing: off, blank name, no phone, blank phone', n)
)
from generate_series(3, 6) n;
select ok(
  pg_temp.account(7) = any (current_setting('test.accounts')::uuid[]),
  'S415: an unknown timezone does not fail the account list'
);
select is(
  (select jsonb_agg(d ->> 'send_at')
    from jsonb_array_elements(public.due_reminders_to_create(pg_temp.account(7), '2026-12-15T10:00:00Z')) d),
  '["2026-12-15T07:00:00+00:00"]'::jsonb,
  'S415: nor its reminders, which go out at 08:00 in Warsaw'
);

-- ---------------------------------------------------------------------------
-- S69, S71, S73, S74: who is due
-- ---------------------------------------------------------------------------

select results_eq(
  $$ select client_id, due_on, offset_days from due order by client_id, due_on $$,
  $$ values
    (pg_temp.client_id(1), '2027-01-14'::date, 30),
    (pg_temp.client_id(2), '2026-12-22'::date, 7),
    (pg_temp.client_id(6), '2027-01-14'::date, 30),
    (pg_temp.client_id(7), '2026-12-22'::date, 7),
    (pg_temp.client_id(7), '2027-01-14'::date, 30),
    (pg_temp.client_id(13), '2027-01-14'::date, 30),
    (pg_temp.client_id(14), '2027-01-14'::date, 30),
    (pg_temp.client_id(15), '2027-01-14'::date, 30) $$,
  'S69, S71, S73, S74: exactly the due clients of this account, one row per date and offset'
);
select results_eq(
  $$ select client_id from due where client_id in (pg_temp.client_id(1), pg_temp.client_id(25)) $$,
  $$ values (pg_temp.client_id(1)) $$,
  'S462: a client with reminders off gets nothing, another client of the account still does'
);
select is(
  (select equipment_id from due where client_id = pg_temp.client_id(1)),
  pg_temp.equipment_id(1),
  'S71: one service keeps its equipment id'
);
select ok(
  (select equipment_id is null from due where client_id = pg_temp.client_id(6)),
  'S71: two services with one due date have no equipment id'
);
select is(
  (select services from due where client_id = pg_temp.client_id(6)),
  '[{"name": null, "template_key": "chimney_inspection"}, {"name": "Kocioł", "template_key": null}]'::jsonb,
  'S71: both services, in sort_order, an archived type included'
);
select results_eq(
  $$ select client_name, client_phone, business_name, business_phone, template from due
    where client_id = pg_temp.client_id(1) $$,
  $$ select 'Klient 1', '+48601234567', 'Firma 1', '+48601234567', sms_template
    from public.profiles where user_id = pg_temp.account(1) $$,
  'the row holds the decrypted client and business data and the template'
);

-- ---------------------------------------------------------------------------
-- S75: the local day and 08:00
-- ---------------------------------------------------------------------------

select pg_temp.client(41, 2), pg_temp.equipment(41, 41, 2, '2026-07-22');
select pg_temp.client(42, 2), pg_temp.equipment(42, 42, 2, '2027-01-22');
select pg_temp.client(43, 2), pg_temp.equipment(43, 43, 2, '2027-04-04');

select results_eq(
  $$ select client_id, send_at from jsonb_to_recordset(public.due_reminders_to_create(
      pg_temp.account(2), '2026-07-14T22:30:00Z')) as d(client_id uuid, send_at timestamptz) $$,
  $$ values (pg_temp.client_id(41), '2026-07-15T06:00:00Z'::timestamptz) $$,
  'S75: at 22:30 UTC in July it is the next day in Warsaw, sent at 06:00 UTC'
);
select results_eq(
  $$ select client_id, send_at from jsonb_to_recordset(public.due_reminders_to_create(
      pg_temp.account(2), '2027-01-15T12:00:00Z')) as d(client_id uuid, send_at timestamptz) $$,
  $$ values (pg_temp.client_id(42), '2027-01-15T07:00:00Z'::timestamptz) $$,
  'S75: in January 08:00 in Warsaw is 07:00 UTC'
);
select results_eq(
  $$ select client_id, send_at from jsonb_to_recordset(public.due_reminders_to_create(
      pg_temp.account(2), '2027-03-27T23:30:00Z')) as d(client_id uuid, send_at timestamptz) $$,
  $$ values (pg_temp.client_id(43), '2027-03-28T06:00:00Z'::timestamptz) $$,
  'on the day the clocks go forward 08:00 is already summer time'
);

-- ---------------------------------------------------------------------------
-- S415: every account works in Polish time, whatever its timezone
-- ---------------------------------------------------------------------------

-- The day the clocks go back, and for each of the four days a client booked from
-- the first moment of that day, who gets nothing, and one booked a minute before.
select pg_temp.client(44, 2), pg_temp.equipment(44, 44, 2, '2027-11-07');
create temporary table days (n int, run_at timestamptz, due_on date, midnight timestamptz) on commit drop;
insert into days values
  (1, '2027-01-15T01:10:00Z', '2027-01-22', '2027-01-14T23:00:00Z'),
  (2, '2026-07-15T01:10:00Z', '2026-07-22', '2026-07-14T22:00:00Z'),
  (3, '2027-03-28T01:10:00Z', '2027-04-04', '2027-03-27T23:00:00Z'),
  (4, '2027-10-31T01:10:00Z', '2027-11-07', '2027-10-30T22:00:00Z');
select pg_temp.client(50 + n, 1), pg_temp.equipment(50 + n, 50 + n, 1, due_on), pg_temp.booking(50 + n, midnight),
  pg_temp.client(80 + n, 1), pg_temp.equipment(80 + n, 80 + n, 1, due_on),
  pg_temp.booking(80 + n, midnight - interval '1 minute')
from days;

select results_eq(
  $$ select client_id, send_at from jsonb_to_recordset(public.due_reminders_to_create(
      pg_temp.account(2), '2027-10-30T22:30:00Z')) as d(client_id uuid, send_at timestamptz) $$,
  $$ values (pg_temp.client_id(44), '2027-10-31T07:00:00Z'::timestamptz) $$,
  'S415: on the day the clocks go back 08:00 is already winter time'
);
select is(
  (select jsonb_agg(d ->> 'client_id')
    from jsonb_array_elements(public.due_reminders_to_create(pg_temp.account(1), run_at)) d),
  jsonb_build_array(pg_temp.client_id(80 + n)),
  format('S415: %s: a booking from midnight in Warsaw on counts, one a minute before does not', due_on - 7)
) from days order by n;

select set_config('test.warsaw', (
  select jsonb_agg(public.due_reminders_to_create(pg_temp.account(a), run_at) order by a, n)
  from days, unnest(array[1, 2]) a)::text, true);
create function pg_temp.in_zone(p_zone text) returns jsonb language plpgsql as $$
begin
  update public.profiles set timezone = p_zone where user_id in (pg_temp.account(1), pg_temp.account(2));
  return (select jsonb_agg(public.due_reminders_to_create(pg_temp.account(a), run_at) order by a, n)
    from days, unnest(array[1, 2]) a);
end;
$$;
select is(
  pg_temp.in_zone(z), current_setting('test.warsaw')::jsonb,
  format('S415: the same reminders on all four days with the timezone %L', z)
) from unnest(array['Etc/GMT-14', 'America/New_York', 'Mars/Olympus', '']) z;

-- ---------------------------------------------------------------------------
-- S422: the names and the template have a largest length
-- ---------------------------------------------------------------------------

select pg_temp.client(91, 4), pg_temp.equipment(91, 91, 4, '2027-01-22');
update public.clients set name = public.pii_encrypt_for(user_id, repeat('ż', 201)) where id = pg_temp.client_id(91);
update public.service_types set name = repeat('ś', 201) where id = pg_temp.account(4);
update public.profiles set business_name = repeat('ą', 201), sms_template = repeat('ć', 1001)
where user_id = pg_temp.account(4);
select results_eq(
  $$ select client_name, business_name, services -> 0 ->> 'name', template
    from jsonb_to_recordset(public.due_reminders_to_create(pg_temp.account(4), '2027-01-15T10:00:00Z'))
      as d(client_name text, business_name text, services jsonb, template text) $$,
  $$ values (repeat('ż', 200), repeat('ą', 200), repeat('ś', 200), repeat('ć', 1000)) $$,
  'S422: names come back with at most 200 characters and the template with 1,000'
);

-- A text of any length is stored cut, so the row stays small enough for the phone to cancel it.
set local role service_role;
select is(
  public.create_due_reminders(pg_temp.account(4), jsonb_build_array(jsonb_build_object(
    'client_id', pg_temp.client_id(91), 'due_on', '2027-01-22', 'offset_days', 7, 'send_at', '2027-01-15T07:00:00Z',
    'phone', repeat('1', 20000), 'body', repeat('ż', 30000)))),
  1, 'S422: a reminder with a very long text is created'
);
reset role;
select results_eq(
  $$ select char_length(public.pii_decrypt_for(user_id, phone)), char_length(public.pii_decrypt_for(user_id, body))
    from public.reminders where user_id = pg_temp.account(4) $$,
  $$ values (50, 4000) $$,
  'S422: its number is cut to 50 characters and its text to 4,000'
);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"d7000000-0000-4000-8000-000000000004","role":"authenticated"}', true);
update public.reminders set status = 'cancelled';
reset role;
select is(
  (select status from public.reminders where user_id = pg_temp.account(4)), 'cancelled',
  'S422: and the phone can cancel it'
);

-- ---------------------------------------------------------------------------
-- S70, S76: create
-- ---------------------------------------------------------------------------

-- What the function sends, for every due row.
select set_config('test.new', (
  select jsonb_agg(jsonb_build_object('client_id', client_id, 'due_on', due_on, 'offset_days', offset_days,
    'send_at', send_at, 'equipment_id', equipment_id, 'phone', client_phone, 'body', 'Tekst ' || client_name))
  from due
)::text, true);

set local role service_role;
select is(
  public.create_due_reminders('d7000000-0000-4000-8000-000000000001', current_setting('test.new')::jsonb),
  8, 'the first create inserts every row'
);
select is(
  public.create_due_reminders('d7000000-0000-4000-8000-000000000001', current_setting('test.new')::jsonb),
  0, 'S70: a second create inserts nothing'
);
reset role;

select results_eq(
  $$ select kind, status, equipment_id, send_at, public.pii_decrypt_for(user_id, phone),
      public.pii_decrypt_for(user_id, body)
    from public.reminders where client_id = pg_temp.client_id(1) $$,
  $$ values ('due', 'pending', pg_temp.equipment_id(1), '2026-12-15T07:00:00Z'::timestamptz,
      '+48601234567', 'Tekst Klient 1') $$,
  'S76: a pending due reminder whose phone and body decrypt with pii_decrypt_for'
);

update public.reminders set status = 'cancelled' where client_id = pg_temp.client_id(1);
update public.reminders set deleted_at = now() where client_id = pg_temp.client_id(2);
select is(
  public.create_due_reminders(pg_temp.account(1), current_setting('test.new')::jsonb),
  0, 'S70: still nothing after one row was cancelled and one soft-deleted'
);
select is(
  public.due_reminders_to_create(pg_temp.account(1), '2026-12-15T10:00:00Z'),
  '[]'::jsonb,
  'S70: nothing is left to create, cancelled and soft-deleted rows included'
);

-- ---------------------------------------------------------------------------
-- One account never writes with another's client or equipment
-- ---------------------------------------------------------------------------

select is(
  public.create_due_reminders(pg_temp.account(2), jsonb_build_array(
    jsonb_build_object('client_id', pg_temp.client_id(3), 'due_on', '2027-01-13', 'offset_days', 30,
      'send_at', '2026-12-15T07:00:00Z', 'equipment_id', null, 'phone', '+48601234567', 'body', 'x'),
    jsonb_build_object('client_id', pg_temp.client_id(32), 'due_on', '2027-01-13', 'offset_days', 30,
      'send_at', '2026-12-15T07:00:00Z', 'equipment_id', pg_temp.equipment_id(3), 'phone', '+48601234567',
      'body', 'x')
  )),
  0, 'another account''s client or equipment is skipped'
);
select is(
  (select count(*)::int from public.reminders where user_id = pg_temp.account(2)),
  0, 'and leaves no row'
);
select is(
  (select jsonb_agg(d ->> 'client_id')
    from jsonb_array_elements(public.due_reminders_to_create(pg_temp.account(2), '2026-12-15T10:00:00Z')) d),
  jsonb_build_array(pg_temp.client_id(32)),
  'another account''s list holds only its own client'
);

select * from finish();
rollback;
