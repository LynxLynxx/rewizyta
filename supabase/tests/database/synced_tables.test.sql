-- pgTAP tests for supabase/migrations/*_synced_tables.sql: own-rows RLS and the
-- grants on every synced table, the account-scoped foreign keys, the server-only
-- columns and server_updated_at. Run with `supabase test db`.
--
-- Accounts: A = aaaaaaaa-…, B = bbbbbbbb-…. Fixture ids: the first digit is the
-- table (1 clients, 2 trades, 3 service_types, 4 equipment, 5 appointments,
-- 6 visits, 7 visit_items, 8 devices, 9 reminders), the last the account.
begin;

select plan(146);

select set_config('test.tables',
  'profiles,clients,trades,service_types,equipment,appointments,visits,visit_items,devices,reminders', true);

-- The sign-up trigger gives each account a data key and a profile.
insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com');

-- One row per table for each account, written as postgres (BYPASSRLS). The
-- bytea columns hold a placeholder: these tests are about rows, not ciphertext.
do $$
declare
  u uuid;
  s text;
begin
  foreach s in array array['a', 'b'] loop
    u := case s when 'a' then 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' else 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' end;
    insert into public.clients (id, user_id, name)
      values (('10000000-0000-4000-8000-00000000000' || s)::uuid, u, '\x00');
    insert into public.trades (id, user_id, template_key)
      values (('20000000-0000-4000-8000-00000000000' || s)::uuid, u, 'chimney');
    insert into public.service_types (id, user_id, trade_id, cycle_months, template_key)
      values (('30000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('20000000-0000-4000-8000-00000000000' || s)::uuid, 12, 'chimney_inspection');
    insert into public.equipment (id, user_id, client_id, service_type_id)
      values (('40000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('10000000-0000-4000-8000-00000000000' || s)::uuid, ('30000000-0000-4000-8000-00000000000' || s)::uuid);
    insert into public.appointments (id, user_id, client_id, starts_at)
      values (('50000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('10000000-0000-4000-8000-00000000000' || s)::uuid, '2026-12-03T08:00:00Z');
    insert into public.visits (id, user_id, client_id, done_at, appointment_id)
      values (('60000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('10000000-0000-4000-8000-00000000000' || s)::uuid, '2026-12-03', ('50000000-0000-4000-8000-00000000000' || s)::uuid);
    insert into public.visit_items (id, user_id, visit_id, equipment_id)
      values (('70000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('60000000-0000-4000-8000-00000000000' || s)::uuid, ('40000000-0000-4000-8000-00000000000' || s)::uuid);
    insert into public.devices (id, user_id, platform)
      values (('80000000-0000-4000-8000-00000000000' || s)::uuid, u, 'android');
    insert into public.reminders (id, user_id, client_id, kind, equipment_id, send_at, phone, body)
      values (('90000000-0000-4000-8000-00000000000' || s)::uuid, u,
        ('10000000-0000-4000-8000-00000000000' || s)::uuid, 'manual',
        ('40000000-0000-4000-8000-00000000000' || s)::uuid, '2026-12-03T08:00:00Z', '\x00', '\x00');
  end loop;
end;
$$;
-- A pending reminder the server made for A.
insert into public.reminders (id, user_id, client_id, kind, equipment_id, due_on, offset_days, send_at, phone, body)
values ('91000000-0000-4000-8000-00000000000a', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '10000000-0000-4000-8000-00000000000a', 'due', '40000000-0000-4000-8000-00000000000a',
  '2027-01-01', 30, '2026-12-02T08:00:00Z', '\x00', '\x00');
set constraints all immediate;

-- ---------------------------------------------------------------------------
-- Catalog
-- ---------------------------------------------------------------------------

select ok(
  (select bool_and(relrowsecurity and relforcerowsecurity) from pg_class
   where oid in (select ('public.' || t)::regclass from unnest(string_to_array(current_setting('test.tables'), ',')) t)),
  'RLS is enabled and forced on every synced table'
);
select is(
  (select count(*)::int from pg_policies
   where schemaname = 'public' and tablename = any(string_to_array(current_setting('test.tables'), ','))),
  10,
  'one policy per synced table'
);

-- Every foreign key between synced tables is (user_id, x_id) → x (user_id, id).
select results_eq(
  $$select count(*)::int, count(*) filter (
      where array_length(c.conkey, 1) = 2
        and c.condeferrable and c.condeferred
        and (select attname from pg_attribute where attrelid = c.conrelid and attnum = c.conkey[1]) = 'user_id'
        and (select array_agg(attname order by k.ord) from unnest(c.confkey) with ordinality k(attnum, ord)
             join pg_attribute a on a.attrelid = c.confrelid and a.attnum = k.attnum) = array['user_id', 'id']::name[]
    )::int
    from pg_constraint c
    where c.contype = 'f'
      and c.conrelid::regclass::text = any(string_to_array(current_setting('test.tables'), ','))
      and c.confrelid::regclass::text = any(string_to_array(current_setting('test.tables'), ','))$$,
  $$values (11, 11)$$,
  'all eleven foreign keys between synced tables are account-scoped and checked at commit'
);

-- ---------------------------------------------------------------------------
-- anon reaches nothing
-- ---------------------------------------------------------------------------

select ok(
  not has_table_privilege('anon', 'public.' || t, 'select, insert, update, delete, truncate, references, trigger'),
  format('anon holds no privilege on %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

set local role anon;
select throws_ok(
  format('select 1 from public.%I', t), '42501', format('permission denied for table %s', t),
  format('anon cannot read %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;
reset role;

-- ---------------------------------------------------------------------------
-- Signed in as A
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select is(current_user::text, 'authenticated', 'the tests below run as authenticated, not as postgres');

-- Reads: A's rows and nothing else.
select results_eq(
  format('select distinct user_id from public.%I', t),
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid)$$,
  format('A reads only its own %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

-- Updates: B's rows are invisible, so nothing changes.
select is_empty(
  format($$update public.%I set updated_at = '2000-01-01' where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' returning 1$$, t),
  format('A cannot update B''s %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

-- Deletes: soft only, so no DELETE grant at all.
select throws_ok(
  format($$delete from public.%I where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'$$, t),
  '42501', format('permission denied for table %s', t),
  format('A cannot delete from %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

-- Inserts in B's name fail the policy.
select throws_ok(
  sql, '42501', format('new row violates row-level security policy for table "%s"', t),
  format('A cannot insert a %s row for B', t)
) from (values
  ('clients', $$insert into public.clients (id, user_id, name) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '\x00')$$),
  ('trades', $$insert into public.trades (id, user_id, name) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'x')$$),
  ('service_types', $$insert into public.service_types (id, user_id, name, cycle_months) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'x', 12)$$),
  ('equipment', $$insert into public.equipment (id, user_id, client_id, service_type_id) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
     '10000000-0000-4000-8000-00000000000b', '30000000-0000-4000-8000-00000000000b')$$),
  ('appointments', $$insert into public.appointments (id, user_id, client_id, starts_at) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '10000000-0000-4000-8000-00000000000b', now())$$),
  ('visits', $$insert into public.visits (id, user_id, client_id, done_at) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '10000000-0000-4000-8000-00000000000b', '2026-12-03')$$),
  ('visit_items', $$insert into public.visit_items (id, user_id, visit_id, equipment_id) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
     '60000000-0000-4000-8000-00000000000b', '40000000-0000-4000-8000-00000000000b')$$),
  ('devices', $$insert into public.devices (id, user_id, platform) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'ios')$$),
  ('reminders', $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body) values
    (gen_random_uuid(), 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '10000000-0000-4000-8000-00000000000b',
     'manual', now(), '\x00', '\x00')$$)
) v(t, sql);

-- A's own rows cannot be handed to B either. (The server's reminder is left
-- out: reminders_check_phone_write() refuses any change to it before RLS does.)
select throws_ok(
  format($$update public.%I set user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    and id <> '91000000-0000-4000-8000-00000000000a'$$, t),
  '42501', format('new row violates row-level security policy for table "%s"', t),
  format('A cannot move its %s to B', t)
) from unnest(array['clients', 'trades', 'service_types', 'equipment', 'appointments', 'visits', 'visit_items', 'devices', 'reminders']) t;

-- A row of A's cannot point at B's parent: the foreign keys include user_id.
select throws_ok(
  $$insert into public.equipment (id, user_id, client_id, service_type_id) values
    (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '10000000-0000-4000-8000-00000000000b', '30000000-0000-4000-8000-00000000000a')$$,
  '23503', null,
  'A cannot attach equipment to B''s client'
);

-- profiles: the row comes from sign-up; the entitlement and the sender name are the server's.
select throws_ok(
  $$insert into public.profiles (user_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '42501', 'permission denied for table profiles', 'A cannot insert a profile'
);
select throws_ok(
  $$update public.profiles set paid_until = '2099-12-31'$$,
  '42501', 'permission denied for table profiles', 'A cannot extend paid_until'
);
select throws_ok(
  $$update public.profiles set sms_balance = 1000$$,
  '42501', 'permission denied for table profiles', 'A cannot top up sms_balance'
);
select throws_ok(
  $$update public.profiles set sms_sender_name = 'BANK'$$,
  '42501', 'permission denied for table profiles', 'A cannot set its own sender name'
);
select results_eq(
  $$update public.profiles set business_name = 'Kominiarstwo Test', updated_at = now() returning business_name$$,
  $$values ('Kominiarstwo Test')$$,
  'A updates its own settings'
);
select results_eq(
  $$select reminders_enabled from public.profiles$$,
  $$values (true)$$,
  'a new account has automatic reminders on'
);
select results_eq(
  $$update public.profiles set reminders_enabled = false, updated_at = now() returning reminders_enabled$$,
  $$values (false)$$,
  'A turns its own automatic reminders off'
);

-- reminders: delivery is the server's.
select throws_ok(
  $$update public.reminders set sent_at = now()$$,
  '42501', 'permission denied for table reminders', 'A cannot write sent_at'
);
select throws_ok(
  $$update public.reminders set provider_message_id = 'x'$$,
  '42501', 'permission denied for table reminders', 'A cannot write provider_message_id'
);
select throws_ok(
  $$update public.reminders set error = 'x'$$,
  '42501', 'permission denied for table reminders', 'A cannot write error'
);
select throws_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, sent_at) values
    (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-00000000000a',
     'manual', now(), '\x00', '\x00', now())$$,
  '42501', 'permission denied for table reminders', 'A cannot insert sent_at'
);
select throws_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body) values
    (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-00000000000a',
     'due', now(), '\x00', '\x00')$$,
  '42501', 'reminders: the phone creates only manual reminders, pending or cancelled',
  'A cannot create an automatic reminder'
);
select throws_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, status) values
    (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-00000000000a',
     'manual', now(), '\x00', '\x00', 'sent')$$,
  '42501', 'reminders: the phone creates only manual reminders, pending or cancelled',
  'A cannot create a reminder as sent'
);
select throws_ok(
  $$update public.reminders set status = 'sent' where id = '90000000-0000-4000-8000-00000000000a'$$,
  '42501', 'reminders: the phone changes only a pending reminder, and only to pending or cancelled',
  'A cannot mark its reminder sent'
);
-- An automatic reminder is the server's message: the phone only cancels or
-- deletes it. Its key for the daily job (equipment, due date, offset) stays.
select throws_ok(
  $$update public.reminders set offset_days = 7, updated_at = now()
    where id = '91000000-0000-4000-8000-00000000000a'$$,
  '42501', 'reminders: the phone only cancels or deletes an automatic reminder',
  'A cannot move the server''s pending reminder'
);

-- sync_push upserts: cancelling an existing pending reminder, automatic or
-- manual, goes through; a reminder created and cancelled offline arrives as an
-- insert that is already cancelled.
select lives_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, status)
    values ('91000000-0000-4000-8000-00000000000a', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-00000000000a', 'due', now(), '\x00', '\x00', 'cancelled')
    on conflict (id) do update set status = excluded.status, updated_at = now()$$,
  'A cancels the server''s pending reminder through an upsert'
);
select lives_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, status) values
    (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10000000-0000-4000-8000-00000000000a',
     'manual', now(), '\x00', '\x00', 'cancelled')$$,
  'A pushes a manual reminder it cancelled offline'
);

-- Own rows: A writes and soft-deletes in every table.
select lives_ok(sql, format('A inserts its own %s', t)) from (values
  ('clients', $$insert into public.clients (id, user_id, name) values
    ('10000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '\x00')$$),
  ('trades', $$insert into public.trades (id, user_id, name) values
    ('20000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'Studnie')$$),
  ('service_types', $$insert into public.service_types (id, user_id, trade_id, name, cycle_months) values
    ('30000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '20000000-0000-4000-8000-0000000000ca', 'Czyszczenie studni', 24)$$),
  ('equipment', $$insert into public.equipment (id, user_id, client_id, service_type_id) values
    ('40000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '10000000-0000-4000-8000-0000000000ca', '30000000-0000-4000-8000-0000000000ca')$$),
  ('appointments', $$insert into public.appointments (id, user_id, client_id, starts_at) values
    ('50000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '10000000-0000-4000-8000-0000000000ca', now())$$),
  ('visits', $$insert into public.visits (id, user_id, client_id, done_at) values
    ('60000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '10000000-0000-4000-8000-0000000000ca', '2026-12-03')$$),
  ('visit_items', $$insert into public.visit_items (id, user_id, visit_id, equipment_id) values
    ('70000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '60000000-0000-4000-8000-0000000000ca', '40000000-0000-4000-8000-0000000000ca')$$),
  ('devices', $$insert into public.devices (id, user_id, platform, push_provider) values
    ('80000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'android', 'fcm')$$),
  ('reminders', $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body) values
    ('90000000-0000-4000-8000-0000000000ca', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
     '10000000-0000-4000-8000-0000000000ca', 'manual', now(), '\x00', '\x00')$$)
) v(t, sql);

select results_eq(
  format($$update public.%I set deleted_at = now(), updated_at = now()
           where id::text like '%%0000000000ca' returning 1$$, t),
  $$values (1)$$,
  format('A soft-deletes its own %s', t)
) from unnest(array['clients', 'trades', 'service_types', 'equipment', 'appointments', 'visits', 'visit_items', 'devices']) t;

select results_eq(
  $$update public.reminders set status = 'cancelled', deleted_at = now(), updated_at = now()
    where id = '90000000-0000-4000-8000-0000000000ca' returning status$$,
  $$values ('cancelled')$$,
  'A cancels and soft-deletes its own pending reminder'
);

reset role;

-- A reminder the server sent is no longer the phone's to change.
update public.reminders set status = 'sent', sent_at = now() where id = '90000000-0000-4000-8000-00000000000a';
set local role authenticated;
select throws_ok(
  $$update public.reminders set status = 'pending' where id = '90000000-0000-4000-8000-00000000000a'$$,
  '42501', 'reminders: the phone changes only a pending reminder, and only to pending or cancelled',
  'A cannot put a sent reminder back to pending'
);
select throws_ok(
  $$insert into public.reminders (id, user_id, client_id, kind, send_at, phone, body, status)
    values ('90000000-0000-4000-8000-00000000000a', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-00000000000a', 'manual', now(), '\x00', '\x00', 'pending')
    on conflict (id) do update set status = excluded.status, updated_at = now()$$,
  '42501', 'reminders: the phone changes only a pending reminder, and only to pending or cancelled',
  'A cannot upsert a sent reminder back to pending'
);
select throws_ok(
  $$update public.reminders set body = '\x01' where id = '90000000-0000-4000-8000-00000000000a'$$,
  '42501', 'reminders: the phone changes only a pending reminder, and only to pending or cancelled',
  'A cannot rewrite a sent reminder'
);
reset role;

-- B's rows are as the fixture left them.
select is_empty(
  format($$select 1 from public.%I where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' and updated_at = '2000-01-01'$$, t),
  format('B''s %s are unchanged', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

-- ---------------------------------------------------------------------------
-- server_updated_at is the server's clock, whatever the payload says
-- ---------------------------------------------------------------------------

select is_empty(
  format($$with u as (update public.%I set server_updated_at = '2000-01-01' returning server_updated_at)
           select 1 from u where server_updated_at <> now()$$, t),
  format('an update stamps server_updated_at on %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

insert into public.devices (id, user_id, platform, server_updated_at) values
  ('80000000-0000-4000-8000-0000000000aa', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ios', '2000-01-01');
select is(
  (select server_updated_at from public.devices where id = '80000000-0000-4000-8000-0000000000aa'),
  now(),
  'an insert stamps server_updated_at'
);

-- ---------------------------------------------------------------------------
-- Foreign-key actions (the purge and account deletion)
-- ---------------------------------------------------------------------------

delete from public.appointments where id = '50000000-0000-4000-8000-00000000000a';
select is(
  (select row(appointment_id, user_id)::text from public.visits where id = '60000000-0000-4000-8000-00000000000a'),
  row(null::uuid, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid)::text,
  'deleting an appointment clears visits.appointment_id and keeps user_id'
);

delete from public.equipment where id = '40000000-0000-4000-8000-00000000000a';
select ok(
  (select equipment_id is null and user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
   from public.reminders where id = '90000000-0000-4000-8000-00000000000a')
    and not exists (select 1 from public.visit_items where id = '70000000-0000-4000-8000-00000000000a'),
  'deleting equipment clears reminders.equipment_id and deletes its visit items'
);

select throws_ok(
  $$delete from public.service_types where id = '30000000-0000-4000-8000-00000000000b'$$,
  '23503', null,
  'a service type in use cannot be deleted'
);

delete from public.clients where id = '10000000-0000-4000-8000-00000000000a';
select ok(
  not exists (select 1 from public.visits where client_id = '10000000-0000-4000-8000-00000000000a')
    and not exists (select 1 from public.reminders where client_id = '10000000-0000-4000-8000-00000000000a'),
  'deleting a client deletes its visits and reminders'
);

delete from auth.users where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
select is_empty(
  format($$select 1 from public.%I where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'$$, t),
  format('deleting the auth user deletes the account''s %s', t)
) from unnest(string_to_array(current_setting('test.tables'), ',')) t;

select * from finish();
rollback;
