-- pgTAP tests for the nightly purge (supabase/migrations/*_purge_deleted.sql):
-- tombstones, purge_deleted(), its cron job, and the purged keys of sync_push
-- and sync_pull. Run with `supabase test db`.
--
-- A pushes a small account through sync_push; rows are then aged by hand as
-- postgres. Ids: the first digit is the table (1 clients, 2 trades, 3 service
-- types, 4 equipment, 5 appointments, 6 visits, 7 visit items, 8 devices,
-- 9 reminders), the last three the row (a01 …) or B's row (b01). Everything
-- runs in one transaction, so now() is the purge's purged_at.
begin;

select plan(40);

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com');

-- ---------------------------------------------------------------------------
-- Catalog
-- ---------------------------------------------------------------------------

select ok(
  (select relrowsecurity and relforcerowsecurity from pg_class where oid = 'public.tombstones'::regclass),
  'tombstones has RLS enabled and forced'
);
select is(
  (select string_agg(cmd || ' to ' || array_to_string(roles, ','), '; ') from pg_policies
   where schemaname = 'public' and tablename = 'tombstones'),
  'SELECT to authenticated',
  'one policy: a signed-in user reads its own tombstones'
);
select ok(
  has_table_privilege('authenticated', 'public.tombstones', 'select')
    and not bool_or(has_table_privilege('authenticated', 'public.tombstones', p))
    and not bool_or(has_table_privilege('anon', 'public.tombstones', p || ', select')),
  'authenticated may only read tombstones, anon nothing'
) from unnest(array['insert', 'update', 'delete', 'truncate']) p;
select ok(
  not bool_or(has_function_privilege(r, 'public.purge_deleted()', 'execute')),
  'no API role may run purge_deleted(), the service role included'
) from unnest(array['anon', 'authenticated', 'service_role']) r;
select results_eq(
  $$select schedule, command, username from cron.job where jobname = 'purge-deleted'$$,
  $$values ('0 3 * * *'::text, 'select public.purge_deleted()'::text, 'postgres'::text)$$,
  'cron runs the purge nightly at 03:00 UTC as postgres'
);
select is(
  (select string_agg(tgrelid::regclass::text, ', ' order by tgrelid::regclass::text) from pg_trigger
   where tgname = 'tombstone_purged_row'),
  'appointments, clients, devices, equipment, reminders, service_types, trades, visit_items, visits',
  'every synced table but profiles writes tombstones'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select throws_ok($$select public.purge_deleted()$$, '42501', null, 'a signed-in user cannot run the purge');
select throws_ok(
  $$insert into public.tombstones (id, user_id, entity)
    values (gen_random_uuid(), 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'clients')$$,
  '42501', null, 'nor write a tombstone'
);
reset role;
set local role service_role;
select throws_ok($$select public.purge_deleted()$$, '42501', null, 'nor can the service role');
reset role;

-- ---------------------------------------------------------------------------
-- A's account, then aged: 31 days is purged, 29 days stays
-- ---------------------------------------------------------------------------

set local role authenticated;
select is(
  public.sync_push($j${
    "trades": [
      {"id": "20000000-0000-4000-8000-000000000a01", "name": "Branża 1", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "20000000-0000-4000-8000-000000000a02", "name": "Branża 2", "updated_at": "2026-01-01T00:00:00Z"}],
    "service_types": [
      {"id": "30000000-0000-4000-8000-000000000a01", "trade_id": "20000000-0000-4000-8000-000000000a02",
        "template_key": "chimney_inspection", "cycle_months": 12, "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "30000000-0000-4000-8000-000000000a02", "trade_id": "20000000-0000-4000-8000-000000000a02",
        "name": "Usługa 2", "cycle_months": 12, "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "30000000-0000-4000-8000-000000000a03", "trade_id": "20000000-0000-4000-8000-000000000a01",
        "name": "Usługa 3", "cycle_months": 12, "updated_at": "2026-01-01T00:00:00Z"}],
    "clients": [
      {"id": "10000000-0000-4000-8000-000000000a01", "name": "Klient 1", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "10000000-0000-4000-8000-000000000a02", "name": "Klient 2", "phone": "+48601234567",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "10000000-0000-4000-8000-000000000a03", "name": "Klient 3", "updated_at": "2026-01-01T00:00:00Z"}],
    "equipment": [
      {"id": "40000000-0000-4000-8000-000000000a01", "client_id": "10000000-0000-4000-8000-000000000a01",
        "service_type_id": "30000000-0000-4000-8000-000000000a01", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "40000000-0000-4000-8000-000000000a02", "client_id": "10000000-0000-4000-8000-000000000a02",
        "service_type_id": "30000000-0000-4000-8000-000000000a02", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "40000000-0000-4000-8000-000000000a03", "client_id": "10000000-0000-4000-8000-000000000a02",
        "service_type_id": "30000000-0000-4000-8000-000000000a03", "updated_at": "2026-01-01T00:00:00Z"}],
    "appointments": [
      {"id": "50000000-0000-4000-8000-000000000a01", "client_id": "10000000-0000-4000-8000-000000000a01",
        "starts_at": "2026-02-01T08:00:00Z", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "50000000-0000-4000-8000-000000000a02", "client_id": "10000000-0000-4000-8000-000000000a02",
        "starts_at": "2026-02-01T09:00:00Z", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "50000000-0000-4000-8000-000000000a03", "client_id": "10000000-0000-4000-8000-000000000a02",
        "starts_at": "2026-02-01T10:00:00Z", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "50000000-0000-4000-8000-000000000a04", "client_id": "10000000-0000-4000-8000-000000000a03",
        "starts_at": "2026-02-01T11:00:00Z", "updated_at": "2026-01-01T00:00:00Z"}],
    "visits": [
      {"id": "60000000-0000-4000-8000-000000000a01", "client_id": "10000000-0000-4000-8000-000000000a01",
        "appointment_id": "50000000-0000-4000-8000-000000000a01", "done_at": "2026-02-01",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "60000000-0000-4000-8000-000000000a02", "client_id": "10000000-0000-4000-8000-000000000a02",
        "appointment_id": "50000000-0000-4000-8000-000000000a02", "done_at": "2026-02-01",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "60000000-0000-4000-8000-000000000a03", "client_id": "10000000-0000-4000-8000-000000000a02",
        "done_at": "2026-03-01", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "60000000-0000-4000-8000-000000000a04", "client_id": "10000000-0000-4000-8000-000000000a02",
        "appointment_id": "50000000-0000-4000-8000-000000000a02", "done_at": "2026-04-01",
        "updated_at": "2026-01-01T00:00:00Z"}],
    "visit_items": [
      {"id": "70000000-0000-4000-8000-000000000a01", "visit_id": "60000000-0000-4000-8000-000000000a01",
        "equipment_id": "40000000-0000-4000-8000-000000000a01", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "70000000-0000-4000-8000-000000000a02", "visit_id": "60000000-0000-4000-8000-000000000a02",
        "equipment_id": "40000000-0000-4000-8000-000000000a02", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "70000000-0000-4000-8000-000000000a03", "visit_id": "60000000-0000-4000-8000-000000000a02",
        "equipment_id": "40000000-0000-4000-8000-000000000a03", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "70000000-0000-4000-8000-000000000a04", "visit_id": "60000000-0000-4000-8000-000000000a03",
        "equipment_id": "40000000-0000-4000-8000-000000000a03", "updated_at": "2026-01-01T00:00:00Z"}],
    "devices": [
      {"id": "80000000-0000-4000-8000-000000000a01", "platform": "android", "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "80000000-0000-4000-8000-000000000a02", "platform": "android", "updated_at": "2026-01-01T00:00:00Z"}],
    "reminders": [
      {"id": "90000000-0000-4000-8000-000000000a01", "client_id": "10000000-0000-4000-8000-000000000a01",
        "kind": "manual", "send_at": "2026-12-10T09:00:00Z", "phone": "+48601234567", "body": "Treść 1",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "90000000-0000-4000-8000-000000000a02", "client_id": "10000000-0000-4000-8000-000000000a02",
        "equipment_id": "40000000-0000-4000-8000-000000000a02",
        "appointment_id": "50000000-0000-4000-8000-000000000a02",
        "kind": "manual", "send_at": "2026-12-10T09:00:00Z", "phone": "+48601234567", "body": "Treść 2",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "90000000-0000-4000-8000-000000000a03", "client_id": "10000000-0000-4000-8000-000000000a02",
        "kind": "manual", "send_at": "2026-12-10T09:00:00Z", "phone": "+48601234567", "body": "Treść 3",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "90000000-0000-4000-8000-000000000a04", "client_id": "10000000-0000-4000-8000-000000000a02",
        "kind": "manual", "send_at": "2026-12-10T09:00:00Z", "phone": "+48601234567", "body": "Treść 4",
        "updated_at": "2026-01-01T00:00:00Z"},
      {"id": "90000000-0000-4000-8000-000000000a05", "client_id": "10000000-0000-4000-8000-000000000a02",
        "kind": "manual", "send_at": "2026-12-10T09:00:00Z", "phone": "+48601234567", "body": "Treść 5",
        "updated_at": "2026-01-01T00:00:00Z"}]
  }$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'A pushes the account'
);
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);
select public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000b01", "name": "Klient B",
  "updated_at": "2026-01-01T00:00:00Z"}]}$j$);
reset role;

-- Soft-deleted 31 days ago: one row in every table (A's profile too, which
-- is never purged), and C1 with its live children. 29 days ago: one row in
-- every table. S3 (31 days) is still used by E3 (29 days); T1's purge clears
-- S3's trade. P2 and E2 are linked from V2 and R2, and P2
-- from V4, which goes the same night.
update public.profiles set deleted_at = now() - interval '31 days'
where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
update public.trades set deleted_at = now() - interval '29 days' where id = '20000000-0000-4000-8000-000000000a02';
update public.service_types set deleted_at = now() - interval '29 days' where id = '30000000-0000-4000-8000-000000000a02';
update public.equipment set deleted_at = now() - interval '29 days' where id = '40000000-0000-4000-8000-000000000a03';
update public.appointments set deleted_at = now() - interval '29 days' where id = '50000000-0000-4000-8000-000000000a03';
update public.visit_items set deleted_at = now() - interval '29 days' where id = '70000000-0000-4000-8000-000000000a04';
-- R2 also stays by its send time, whatever today's date.
update public.reminders set deleted_at = now() - interval '29 days', send_at = now() + interval '7 days'
where id = '90000000-0000-4000-8000-000000000a02';
update public.clients set deleted_at = now() - interval '31 days'
where id in ('10000000-0000-4000-8000-000000000a01', '10000000-0000-4000-8000-000000000b01');
update public.clients set deleted_at = now() - interval '29 days' where id = '10000000-0000-4000-8000-000000000a03';
update public.trades set deleted_at = now() - interval '31 days' where id = '20000000-0000-4000-8000-000000000a01';
update public.service_types set deleted_at = now() - interval '31 days'
where id in ('30000000-0000-4000-8000-000000000a01', '30000000-0000-4000-8000-000000000a03');
update public.equipment set deleted_at = now() - interval '31 days' where id = '40000000-0000-4000-8000-000000000a02';
update public.appointments set deleted_at = now() - interval '31 days' where id = '50000000-0000-4000-8000-000000000a02';
update public.visits set deleted_at = now() - interval '29 days' where id = '60000000-0000-4000-8000-000000000a03';
update public.visits set deleted_at = now() - interval '31 days' where id = '60000000-0000-4000-8000-000000000a04';
update public.visit_items set deleted_at = now() - interval '31 days' where id = '70000000-0000-4000-8000-000000000a03';
update public.devices set deleted_at = now() - interval '31 days' where id = '80000000-0000-4000-8000-000000000a01';
update public.devices set deleted_at = now() - interval '29 days' where id = '80000000-0000-4000-8000-000000000a02';
update public.reminders set deleted_at = now() - interval '31 days' where id = '90000000-0000-4000-8000-000000000a05';
-- Live reminders by send time: 13 months ago goes, 11 months ago stays.
update public.reminders set send_at = now() - interval '13 months' where id = '90000000-0000-4000-8000-000000000a03';
update public.reminders set send_at = now() - interval '11 months' where id = '90000000-0000-4000-8000-000000000a04';

-- S419: the days above become the server's stamp, and deleted_at is set far from
-- it in both directions, so only the stamp decides. A4, live and untouched for 60
-- days, belongs to C3. The trigger would stamp now(), so it is off meanwhile.
create function pg_temp.received(p_table text, p_where text, p_received text, p_deleted_at text)
returns void language plpgsql as $$
begin
  execute format('alter table public.%I disable trigger set_server_updated_at', p_table);
  execute format('update public.%I set server_updated_at = %s, deleted_at = %s where %s',
    p_table, p_received, p_deleted_at, p_where);
  execute format('alter table public.%I enable trigger set_server_updated_at', p_table);
end;
$$;
set constraints all immediate;
select pg_temp.received(t, 'deleted_at is not null', 'deleted_at', $$case when deleted_at < now() - interval '30 days'
  then timestamptz '2999-01-01' else timestamptz '2000-01-01' end$$)
from unnest(array['profiles', 'trades', 'service_types', 'clients', 'equipment', 'appointments', 'visits',
  'visit_items', 'devices', 'reminders']) t;
select pg_temp.received('appointments', $$id = '50000000-0000-4000-8000-000000000a04'$$,
  $$now() - interval '60 days'$$, 'null');
set constraints all deferred;
select is(
  (select count(distinct (deleted_at, server_updated_at))::int from public.clients where deleted_at is not null), 2,
  'the stamps of the deleted rows are set'
);

insert into auth.audit_log_entries (id, payload, created_at, ip_address) values
  (gen_random_uuid(), '{"action":"purge_test_old"}', now() - interval '31 days', ''),
  (gen_random_uuid(), '{"action":"purge_test_young"}', now() - interval '29 days', '');

-- ---------------------------------------------------------------------------
-- The purge, as cron runs it
-- ---------------------------------------------------------------------------

select lives_ok($$select public.purge_deleted()$$, 'postgres runs the purge');

select results_eq(
  $$select entity, id::text from public.tombstones where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    order by entity, id$$,
  $$values
    ('appointments', '50000000-0000-4000-8000-000000000a01'),
    ('appointments', '50000000-0000-4000-8000-000000000a02'),
    ('clients', '10000000-0000-4000-8000-000000000a01'),
    ('devices', '80000000-0000-4000-8000-000000000a01'),
    ('equipment', '40000000-0000-4000-8000-000000000a01'),
    ('equipment', '40000000-0000-4000-8000-000000000a02'),
    ('reminders', '90000000-0000-4000-8000-000000000a01'),
    ('reminders', '90000000-0000-4000-8000-000000000a03'),
    ('reminders', '90000000-0000-4000-8000-000000000a05'),
    ('service_types', '30000000-0000-4000-8000-000000000a01'),
    ('trades', '20000000-0000-4000-8000-000000000a01'),
    ('visit_items', '70000000-0000-4000-8000-000000000a01'),
    ('visit_items', '70000000-0000-4000-8000-000000000a02'),
    ('visit_items', '70000000-0000-4000-8000-000000000a03'),
    ('visits', '60000000-0000-4000-8000-000000000a01'),
    ('visits', '60000000-0000-4000-8000-000000000a04')$$,
  'S419: a tombstone for every row whose deletion arrived over 30 days ago in each table, every child of C1 and E2, and R3 past 12 months; nothing else'
);
select ok(
  (select bool_and(purged_at = now()) from public.tombstones),
  'purged_at is the purge transaction''s start, like server_updated_at'
);
select is(
  (select count(*)::int from public.tombstones t
   where (xpath('/row/n/text()', query_to_xml(
     format('select count(*) as n from public.%I where id = %L', t.entity, t.id), false, true, '')))[1]::text::int > 0),
  0,
  'every tombstoned row is gone from its table'
);
select results_eq(
  $$select id::text from (
      select id from public.clients union all select id from public.trades
      union all select id from public.service_types union all select id from public.equipment
      union all select id from public.appointments union all select id from public.visits
      union all select id from public.visit_items union all select id from public.devices
      union all select id from public.reminders) r
    where id::text like '_0000000-0000-4000-8000-000000000a0_' order by id$$,
  $$values ('10000000-0000-4000-8000-000000000a02'), ('10000000-0000-4000-8000-000000000a03'),
    ('20000000-0000-4000-8000-000000000a02'), ('30000000-0000-4000-8000-000000000a02'),
    ('30000000-0000-4000-8000-000000000a03'), ('40000000-0000-4000-8000-000000000a03'),
    ('50000000-0000-4000-8000-000000000a03'), ('50000000-0000-4000-8000-000000000a04'),
    ('60000000-0000-4000-8000-000000000a02'), ('60000000-0000-4000-8000-000000000a03'),
    ('70000000-0000-4000-8000-000000000a04'),
    ('80000000-0000-4000-8000-000000000a02'), ('90000000-0000-4000-8000-000000000a02'),
    ('90000000-0000-4000-8000-000000000a04')$$,
  'S419: live rows, a row whose deletion arrived 29 days ago in every table and its child, a reminder 11 months old and a service type still in use stay'
);
select results_eq(
  $$select (select appointment_id from public.visits where id = '60000000-0000-4000-8000-000000000a02'),
      (select equipment_id from public.reminders where id = '90000000-0000-4000-8000-000000000a02'),
      (select appointment_id from public.reminders where id = '90000000-0000-4000-8000-000000000a02'),
      (select trade_id from public.service_types where id = '30000000-0000-4000-8000-000000000a03')$$,
  $$values (null::uuid, null::uuid, null::uuid, null::uuid)$$,
  'optional links to purged rows are cleared, the reminder rules letting postgres through'
);
select results_eq(
  $$select payload ->> 'action' from auth.audit_log_entries where payload ->> 'action' like 'purge_test_%'$$,
  $$values ('purge_test_young')$$,
  'audit entries older than 30 days are deleted, younger ones stay'
);
select is(current_setting('rewizyta.purging', true), 'off', 'the purge switches its flag off again');
select is(
  (select count(*)::int from public.profiles where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  1,
  'profiles is never purged, not even soft-deleted 31 days ago'
);

-- ---------------------------------------------------------------------------
-- sync_push: a purged id comes back under purged, and nothing is written
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select set_config('test.push', public.sync_push($j${
  "clients": [{"id": "10000000-0000-4000-8000-000000000a01", "name": "Klient 1 wraca",
    "updated_at": "2030-01-01T00:00:00Z"}],
  "service_types": [{"id": "30000000-0000-4000-8000-000000000a01", "template_key": "chimney_inspection",
    "cycle_months": 12, "updated_at": "2030-01-01T00:00:00Z"}],
  "equipment": [
    {"id": "40000000-0000-4000-8000-000000000a01", "client_id": "10000000-0000-4000-8000-000000000a01",
      "service_type_id": "30000000-0000-4000-8000-000000000a02"},
    {"id": "40000000-0000-4000-8000-000000000a09", "client_id": "10000000-0000-4000-8000-000000000a01",
      "service_type_id": "30000000-0000-4000-8000-000000000a02", "updated_at": "2030-01-01T00:00:00Z"}]
}$j$)::text, true);
select is(
  current_setting('test.push')::jsonb -> 'purged',
  '{"clients": ["10000000-0000-4000-8000-000000000a01"],
    "service_types": ["30000000-0000-4000-8000-000000000a01"],
    "equipment": ["40000000-0000-4000-8000-000000000a01"]}'::jsonb,
  'purged ids come back under purged, a default-catalogue id and a row without updated_at included'
);
select is(current_setting('test.push')::jsonb -> 'stale', '{}'::jsonb, 'never as stale');
select results_eq(
  $$select r ->> 'id', r ->> 'code' from jsonb_array_elements(
      current_setting('test.push')::jsonb -> 'rejected' -> 'equipment') r$$,
  $$values ('40000000-0000-4000-8000-000000000a09', '23503')$$,
  'only the new child of a purged client is rejected (23503), never a purged id'
);
select is(
  (select count(*)::int from public.clients where id = '10000000-0000-4000-8000-000000000a01')
    + (select count(*)::int from public.service_types where id = '30000000-0000-4000-8000-000000000a01')
    + (select count(*)::int from public.equipment where id::text like '40000000-0000-4000-8000-000000000a0%'),
  1,
  'nothing of the purged rows is written back (E3 is the one equipment left)'
);

-- ---------------------------------------------------------------------------
-- sync_pull: purged since the cursor; none on a first pull
-- ---------------------------------------------------------------------------

select results_eq(
  $$select e, i from jsonb_each(public.sync_pull(now() - interval '1 microsecond') -> 'purged') t(e, ids),
      jsonb_array_elements_text(ids) i order by e, i$$,
  $$select entity, id::text from public.tombstones order by entity, id$$,
  'a pull from before the purge lists every tombstone of A''s, keyed by table'
);
select ok(
  not (public.sync_pull(now() - interval '1 microsecond') -> 'purged' -> 'clients'
    ? '10000000-0000-4000-8000-000000000b01'),
  'A''s pull leaves out B''s tombstone'
);
select is(
  public.sync_pull(now()) -> 'purged', '{}'::jsonb,
  'a pull from the purge''s own time lists none (purged_at > since)'
);
select is(public.sync_pull(null) -> 'purged', '{}'::jsonb, 'a first pull (null) lists none');
select ok(
  jsonb_array_length(public.sync_pull(now() - interval '1 microsecond') -> 'changes' -> 'clients') > 0
  and not exists (
    select 1 from jsonb_each(public.sync_pull(now() - interval '1 microsecond') -> 'changes') c(t, rows),
      jsonb_array_elements(rows) r
    where r ->> 'id' in (select id::text from public.tombstones)),
  'no purged id is also in changes'
);
select ok(
  (public.sync_pull(now() - interval '1 microsecond') ->> 'server_now')::timestamptz < now(),
  'server_now stays before the tombstones of a purge still open, so the next pull gets them'
);

-- B sees only its own.
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);
select is(
  public.sync_pull(now() - interval '1 microsecond') -> 'purged',
  '{"clients": ["10000000-0000-4000-8000-000000000b01"]}'::jsonb,
  'B''s pull lists only B''s tombstone'
);
select results_eq(
  $$select id::text from public.tombstones$$,
  $$values ('10000000-0000-4000-8000-000000000b01')$$,
  'B reads only its own tombstones'
);
-- A's purged id is invisible to B: it reads as a new row, and nothing of A's
-- comes back.
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000a01", "name": "Klient B2",
    "updated_at": "2026-01-01T00:00:00Z"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'B pushing an id purged from A is not told about A''s tombstone'
);
reset role;
set local role anon;
select throws_ok($$select count(*) from public.tombstones$$, '42501', null, 'anon cannot read tombstones');
reset role;

-- B's row under A's purged id is purged in turn: the night still succeeds, and
-- the id keeps A's tombstone (ids are minted on the phone; only a reuse of
-- another account's id collides).
select is(
  (select user_id::text from public.clients where id = '10000000-0000-4000-8000-000000000a01'),
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  'B now holds a row under A''s purged id'
);
set constraints all immediate;
select pg_temp.received('clients', $$id = '10000000-0000-4000-8000-000000000a01'$$,
  $$now() - interval '31 days'$$, 'now()');
set constraints all deferred;
select lives_ok($$select public.purge_deleted()$$, 'a purge that meets an id already tombstoned succeeds');
select results_eq(
  $$select (select count(*)::int from public.clients where id = '10000000-0000-4000-8000-000000000a01'),
      (select user_id::text from public.tombstones where id = '10000000-0000-4000-8000-000000000a01')$$,
  $$values (0, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '... B''s row is gone and the id keeps its first tombstone'
);

-- ---------------------------------------------------------------------------
-- Account deletion after a purge, in the same transaction: no tombstone, and
-- the account's tombstones go with it
-- ---------------------------------------------------------------------------

set local role service_role;
select lives_ok(
  $$select public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'A is deleted right after the purge'
);
reset role;
select is(
  (select count(*)::int from public.tombstones where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  0,
  'A''s tombstones went with the account'
);
select results_eq(
  $$select entity, id::text from public.tombstones$$,
  $$values ('clients', '10000000-0000-4000-8000-000000000b01')$$,
  'deleting A wrote no tombstone for its cascaded rows'
);

select * from finish();
rollback;
