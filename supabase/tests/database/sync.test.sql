-- pgTAP tests for sync_push / sync_pull (supabase/migrations/*_sync_rpcs.sql),
-- against the wire contract in docs/BACKEND_SCHEMA.md, "Sync support in
-- Postgres". Run with `supabase test db`.
--
-- now() is fixed for the whole test transaction, so every row written here has
-- server_updated_at = now(). The pull's filter is tested at that edge.
-- Accounts: A = aaaaaaaa-…, B = bbbbbbbb-…. Ids: the first digit is the table
-- (1 clients, 2 trades, 3 service_types, 4 equipment, 5 appointments, 6 visits,
-- 7 visit_items, 8 devices, 9 reminders).
begin;

select plan(95);

-- Not UTC, so the tests show the functions' own time zone at work.
set local timezone = 'Europe/Warsaw';

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com');

-- One row per table, as the phone's DTOs serialise them.
select set_config('test.rows', $j${
  "trades": [{"id": "20000000-0000-4000-8000-000000000001", "name": null, "template_key": "chimney",
    "sort_order": 0, "is_archived": false,
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "service_types": [{"id": "30000000-0000-4000-8000-000000000001",
    "trade_id": "20000000-0000-4000-8000-000000000001", "name": null, "cycle_months": 12,
    "default_price_grosze": 25000, "template_key": "chimney_inspection", "sort_order": 0, "is_archived": false,
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "clients": [{"id": "10000000-0000-4000-8000-000000000001", "name": "Jan Kowalski",
    "phone": "+48601234567", "address_line": "ul. Kwiatowa 1", "town": "Testowo", "postal_code": "00-001",
    "lat": 52.2297, "lng": 21.0122, "note": "Brama od podwórka", "contact_id": "42",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "equipment": [{"id": "40000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001",
    "service_type_id": "30000000-0000-4000-8000-000000000001", "label": "Komin kuchnia", "count": 2,
    "note": "Wejście przez strych", "last_visit_at": "2026-01-15", "next_due_at": "2027-01-15",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "appointments": [{"id": "50000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001", "starts_at": "2027-01-10T08:00:00+00:00",
    "duration_minutes": 60, "status": "planned", "is_time_fixed": true, "route_position": 0,
    "note": "Zadzwonić przed",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "visits": [{"id": "60000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001", "done_at": "2026-01-15", "price_grosze": 25000,
    "note": "Ciąg w normie", "appointment_id": "50000000-0000-4000-8000-000000000001",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "visit_items": [{"id": "70000000-0000-4000-8000-000000000001",
    "visit_id": "60000000-0000-4000-8000-000000000001", "equipment_id": "40000000-0000-4000-8000-000000000001",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "devices": [{"id": "80000000-0000-4000-8000-000000000001", "platform": "android",
    "push_token": "token-1", "push_provider": "fcm", "app_version": "1.0.0",
    "last_seen_at": "2026-12-01T10:00:00+00:00",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "reminders": [{"id": "90000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001", "kind": "manual", "equipment_id": null,
    "appointment_id": null, "due_on": null, "offset_days": null, "send_at": "2026-12-05T09:00:00+00:00",
    "phone": "+48601234567", "body": "Dzień dobry, przypominam o przeglądzie.", "status": "pending",
    "provider_message_id": null, "sent_at": null, "error": null,
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00", "deleted_at": null}],
  "profiles": [{"business_name": "Kominiarstwo Test", "owner_name": "Jan Kowalski",
    "phone": "+48601234567", "sms_template": "Dzień dobry {imie}. {firma}",
    "reminder_offsets_days": [30, 14, 7], "timezone": "Europe/Warsaw", "home_lat": 52.1, "home_lng": 21.1,
    "work_start": "07:30:00", "work_end": "15:00:00", "slots_per_day": 6, "slot_minutes": 45,
    "travel_speed_kmh": 50, "route_mode": "manual", "updated_at": "2030-01-01T00:00:00+00:00"}]
}$j$, true);

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------

select ok(
  bool_and(has_function_privilege('authenticated', f, 'execute')),
  'a signed-in user can call sync_push, sync_pull and their helpers'
) from unnest(array['public.sync_push(jsonb)', 'public.sync_pull(timestamptz)',
  'public.sync_decrypt(text, jsonb)', 'public.sync_watermark()']) f;
select ok(
  not bool_or(has_function_privilege(r, f, 'execute')),
  'anon and the service role cannot call them'
) from unnest(array['public.sync_push(jsonb)', 'public.sync_pull(timestamptz)',
  'public.sync_decrypt(text, jsonb)', 'public.sync_watermark()']) f, unnest(array['anon', 'service_role']) r;
select ok(
  (select pg_has_role(proowner, 'pg_read_all_stats', 'usage') from pg_proc
   where oid = 'public.sync_watermark()'::regprocedure),
  'the watermark''s owner sees every session''s transaction start'
);
select ok(
  (select bool_and(prosecdef = (proname = 'sync_watermark')) from pg_proc
   where pronamespace = 'public'::regnamespace and proname like 'sync\_%'),
  'only the watermark is security definer'
);

-- ---------------------------------------------------------------------------
-- No session
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{}', true);
select throws_ok($$select public.sync_push('{}')$$, '28000', 'sync_push: no session', 'push needs a session');
select throws_ok($$select public.sync_pull(null)$$, '28000', 'sync_pull: no session', 'pull needs a session');

-- ---------------------------------------------------------------------------
-- A pushes one row of every table; parents may come after their children
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);

select is(
  public.sync_push(current_setting('test.rows')::jsonb),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a first push of every table applies every row'
);

select set_config('test.pull', public.sync_pull(null)::text, true);

select ok(
  current_setting('test.pull')::jsonb -> 'changes' -> t
    @> jsonb_build_array(current_setting('test.rows')::jsonb -> t -> 0),
  format('%s round-trips: the pulled row carries every pushed value, personal data decrypted', t)
) from unnest(array['trades', 'service_types', 'clients', 'equipment', 'appointments', 'visits',
  'visit_items', 'devices', 'reminders', 'profiles']) t;

select is(
  (select array_agg(k order by k) from jsonb_object_keys(current_setting('test.pull')::jsonb -> 'changes') k),
  (select array_agg(tgrelid::regclass::text order by tgrelid::regclass::text) from pg_trigger
   where tgname = 'set_server_updated_at'),
  'a pull carries every synced table (every table with the server_updated_at trigger)'
);
select is(
  public.sync_push(current_setting('test.rows')::jsonb),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'replaying the same push is acknowledged with nothing returned'
);
select ok(
  not exists (select 1 from jsonb_each(current_setting('test.pull')::jsonb -> 'changes') t,
    jsonb_array_elements(t.value) r where r ? 'server_updated_at'),
  'pulled rows leave server_updated_at on the server'
);
select ok(
  (current_setting('test.pull')::jsonb -> 'changes' -> 'profiles' -> 0) ? 'user_id'
    and not (current_setting('test.pull')::jsonb -> 'changes' -> 'profiles' -> 0) ? 'id',
  'a pulled profile carries user_id and no id'
);
select is(
  jsonb_typeof(current_setting('test.pull')::jsonb -> 'changes' -> 'clients' -> 0 -> 'lat'),
  'number',
  'encrypted coordinates come back as numbers'
);
select ok(
  (select bool_and(r ->> 'user_id' = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')
   from jsonb_each(current_setting('test.pull')::jsonb -> 'changes') t, jsonb_array_elements(t.value) r),
  'A pulls only its own rows'
);

reset role;

-- At rest: ciphertext, nothing of the plain text.
select is(
  (select count(*)::int from (
    select name as c, 'Kowalski' as p, user_id from public.clients union all
    select phone, '601234567', user_id from public.clients union all
    select address_line, 'Kwiatowa', user_id from public.clients union all
    select lat, '52.2297', user_id from public.clients union all
    select note, 'podw', user_id from public.clients union all
    select label, 'Komin', user_id from public.equipment union all
    select note, 'Zadzwoni', user_id from public.appointments union all
    select note, 'normie', user_id from public.visits union all
    select body, 'przypominam', user_id from public.reminders union all
    select phone, '601234567', user_id from public.reminders union all
    select owner_name, 'Kowalski', user_id from public.profiles union all
    select home_lat, '52.1', user_id from public.profiles
  ) x where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    and (c is null or position(convert_to(p, 'UTF8') in c) > 0)),
  0,
  'personal data is stored encrypted'
);
create function pg_temp.bytea_values_are_pgp(p_user uuid) returns boolean language plpgsql as $f$
declare
  r record;
  v_ok boolean;
begin
  for r in
    select c.relname, a.attname from pg_attribute a join pg_class c on c.oid = a.attrelid
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attnum > 0
      and not a.attisdropped and a.atttypid = 'bytea'::regtype
      and exists (select 1 from pg_attribute u where u.attrelid = c.oid and u.attname = 'user_id')
  loop
    execute format('select bool_and(substr(%I, 1, 1) = ''\xc3''::bytea) from public.%I where user_id = $1',
      r.attname, r.relname)
    into v_ok using p_user;
    if v_ok is false then
      return false;
    end if;
  end loop;
  return true;
end;
$f$;
select ok(
  pg_temp.bytea_values_are_pgp('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  'every bytea value of A''s is an OpenPGP symmetric-key message'
);

-- ---------------------------------------------------------------------------
-- user_id is the caller's
-- ---------------------------------------------------------------------------

set local role authenticated;
select is(
  public.sync_push($j${"devices": [{"id": "80000000-0000-4000-8000-000000000002", "platform": "ios",
    "user_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a row naming another user_id is accepted'
);
reset role;
select is(
  (select user_id from public.devices where id = '80000000-0000-4000-8000-000000000002'),
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid,
  '... and stored under the caller'
);
set local role authenticated;

-- ---------------------------------------------------------------------------
-- Last write wins
-- ---------------------------------------------------------------------------

select set_config('test.r', public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001",
  "name": "Stary", "created_at": "2026-12-01T10:00:00+00:00",
  "updated_at": "2026-11-30T10:00:00+00:00"}]}$j$)::text, true);
select is(
  current_setting('test.r')::jsonb -> 'stale' -> 'clients' -> 0 ->> 'name',
  'Jan Kowalski',
  'an older row comes back as stale, with the server''s values decrypted'
);
select is(
  (current_setting('test.r')::jsonb -> 'stale' -> 'clients' -> 0) - array['user_id'],
  (current_setting('test.pull')::jsonb -> 'changes' -> 'clients' -> 0) - array['user_id'],
  '... in the same shape as a pulled row'
);
select is(current_setting('test.r')::jsonb -> 'rejected', '{}'::jsonb, '... and is not rejected');

select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "name": "Ten sam",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'an equal updated_at is acknowledged with nothing returned'
);
select is(
  public.sync_pull(null) -> 'changes' -> 'clients' -> 0 ->> 'name',
  'Jan Kowalski',
  '... and leaves the server''s row as it was'
);

select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "name": "Jan Nowak",
    "phone": "+48601234567", "note": "Brama od podwórka",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-02T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a newer row is applied with nothing returned'
);
select is(
  public.sync_pull(null) -> 'changes' -> 'clients' -> 0 ->> 'name',
  'Jan Nowak',
  '... and replaces the server''s values'
);

-- An explicit null clears a column; a key the row leaves out keeps its value.
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "note": null,
    "updated_at": "2026-12-02T11:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a partial row is applied'
);
select results_eq(
  $$select r ->> 'note', r ->> 'phone', r ->> 'name', r ->> 'town'
    from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
    where r ->> 'id' = '10000000-0000-4000-8000-000000000001'$$,
  $$values (null::text, '+48601234567', 'Jan Nowak', 'Testowo')$$,
  '... an explicit null clears note, absent keys keep their values'
);

-- Soft delete and restore.
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001",
    "deleted_at": "2026-12-02T12:00:00+00:00", "updated_at": "2026-12-02T12:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a soft delete is applied'
);
select is(
  (select r ->> 'deleted_at' from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' = '10000000-0000-4000-8000-000000000001'),
  '2026-12-02T12:00:00+00:00',
  'soft-deleted rows are pulled'
);
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001",
    "deleted_at": null, "updated_at": "2026-12-02T13:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'deleted_at: null restores the row'
);
select is(
  (select r -> 'deleted_at' from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' = '10000000-0000-4000-8000-000000000001'),
  'null'::jsonb,
  '... and the pull shows it live again'
);

-- ---------------------------------------------------------------------------
-- B and A's ids: rejected, nothing of A's row comes back
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);

select set_config('test.newer', public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001",
  "name": "Przejęty", "created_at": "2026-12-01T10:00:00+00:00",
  "updated_at": "2099-01-01T00:00:00+00:00"}]}$j$)::text, true);
select set_config('test.older', public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001",
  "name": "Przejęty", "created_at": "2026-12-01T10:00:00+00:00",
  "updated_at": "2000-01-01T00:00:00+00:00"}]}$j$)::text, true);

select is(
  current_setting('test.newer')::jsonb,
  '{"stale": {}, "rejected": {"clients": [{"id": "10000000-0000-4000-8000-000000000001", "code": "23505",
    "message": "duplicate key value violates unique constraint \"clients_pkey\""}]}, "purged": {}}'::jsonb,
  'B pushing A''s id gets it rejected, with no stale row'
);
select is(
  current_setting('test.older')::jsonb,
  current_setting('test.newer')::jsonb,
  '... and the same answer whatever its updated_at, so A''s clock cannot be probed'
);
select ok(
  position('Nowak' in current_setting('test.newer')) = 0
    and position('2026-12-02' in current_setting('test.newer')) = 0
    and position('aaaaaaaa' in current_setting('test.newer')) = 0,
  '... and the answer holds nothing of A''s row'
);
select is(
  public.sync_push($j${"equipment": [{"id": "40000000-0000-4000-8000-0000000000b1",
    "client_id": "10000000-0000-4000-8000-000000000001",
    "service_type_id": "30000000-0000-4000-8000-000000000001",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}]}$j$)
    -> 'rejected' -> 'equipment' -> 0 ->> 'code',
  '23503',
  'B cannot attach a row to A''s client'
);
select ok(
  (select bool_and(r ->> 'user_id' = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')
   from jsonb_each(public.sync_pull(null) -> 'changes') t, jsonb_array_elements(t.value) r),
  'B pulls none of A''s rows'
);

reset role;
select results_eq(
  $$select user_id, updated_at from public.clients where id = '10000000-0000-4000-8000-000000000001'$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, '2026-12-02T13:00:00Z'::timestamptz)$$,
  'A''s row is untouched'
);

-- The server soft-deletes A's client; an older edit from a phone gets the deletion back.
update public.clients set deleted_at = '2026-12-02T14:00:00Z', updated_at = '2026-12-02T14:00:00Z'
where id = '10000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "note": "Edycja offline",
    "updated_at": "2026-12-02T13:30:00+00:00"}]}$j$) -> 'stale' -> 'clients' -> 0 ->> 'deleted_at',
  '2026-12-02T14:00:00+00:00',
  'an older edit of a row deleted since comes back stale, deleted'
);
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "deleted_at": null,
    "updated_at": "2026-12-02T15:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a newer restore wins over it'
);

-- The client's own switch for automatic reminders.
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "reminders_enabled": false,
    "updated_at": "2026-12-03T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'S463: a push can turn a client''s reminders off'
);
select is(
  (select r -> 'reminders_enabled' from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' = '10000000-0000-4000-8000-000000000001'),
  'false'::jsonb,
  '... and the pull brings it back'
);
-- An older app sends no reminders_enabled.
select is(
  public.sync_push($j${"clients": [{"id": "10000000-0000-4000-8000-000000000001", "note": "Po zmianie",
    "updated_at": "2026-12-03T11:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a later push without the key is not rejected'
);
select ok(
  (select r @> '{"note": "Po zmianie", "reminders_enabled": false}'
   from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' = '10000000-0000-4000-8000-000000000001'),
  '... and keeps the client''s reminders off'
);
reset role;

-- ---------------------------------------------------------------------------
-- Reminders: the server owns delivery
-- ---------------------------------------------------------------------------

-- The server's pending reminder for A, encrypted under A's key.
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
insert into public.reminders (id, user_id, client_id, kind, equipment_id, due_on, offset_days, send_at,
  phone, body, created_at, updated_at)
values ('91000000-0000-4000-8000-000000000001', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '10000000-0000-4000-8000-000000000001', 'due', '40000000-0000-4000-8000-000000000001', '2027-01-15', 30,
  '2026-12-16T09:00:00Z', public.pii_encrypt('+48601234567'), public.pii_encrypt('Przegląd za 30 dni'),
  '2026-12-01T10:00:00Z', '2026-12-01T10:00:00Z');
-- And one stamped now(), to the microsecond, as the daily job will stamp them.
insert into public.reminders (id, user_id, client_id, kind, equipment_id, due_on, offset_days, send_at,
  phone, body)
values ('91000000-0000-4000-8000-000000000002', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '10000000-0000-4000-8000-000000000001', 'due', '40000000-0000-4000-8000-000000000001', '2027-01-15', 7,
  now() + interval '34 days', public.pii_encrypt('+48601234567'), public.pii_encrypt('Przegląd za 7 dni'));

set local role authenticated;

-- An automatic reminder is the server's message: a change to anything but its
-- status, updated_at and deleted_at is refused, and the server's row comes back.
select is(
  public.sync_push(jsonb_build_object('reminders', jsonb_build_array(jsonb_build_object(
    'id', '91000000-0000-4000-8000-000000000001', 'status', 'cancelled',
    'updated_at', '2026-12-02T10:00:00+00:00') || change))) #>> '{stale,reminders,0,status}',
  'pending',
  format('changing %s of the server''s reminder returns its row as stale', key)
) from (values
  ('offset_days', '{"offset_days": 7}'::jsonb),
  ('due_on', '{"due_on": "2027-02-15"}'),
  ('send_at', '{"send_at": "2026-12-20T09:00:00Z"}'),
  ('equipment_id', '{"equipment_id": null}'),
  ('body', '{"body": "Inna treść"}')
) v(key, change);
select results_eq(
  $$select offset_days, due_on, send_at, equipment_id, public.pii_decrypt(body), status from public.reminders
    where id = '91000000-0000-4000-8000-000000000001'$$,
  $$values (30, '2027-01-15'::date, '2026-12-16T09:00:00Z'::timestamptz,
    '40000000-0000-4000-8000-000000000001'::uuid, 'Przegląd za 30 dni', 'pending')$$,
  '... and the row is as the server wrote it'
);

select is(
  public.sync_push($j${"reminders": [{"id": "91000000-0000-4000-8000-000000000001", "kind": "due",
    "status": "cancelled", "updated_at": "2026-12-02T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'the phone cancels the server''s pending reminder'
);
-- What the phone sends: the whole pulled row, its timestamps in Dart's form
-- (Z, not +00:00), phone and body encrypted again by sync_push.
select is(
  public.sync_push(jsonb_build_object('reminders', jsonb_build_array(
    replace((select r from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'reminders') r
      where r ->> 'id' = '91000000-0000-4000-8000-000000000002')::text, '+00:00"', 'Z"')::jsonb
    || jsonb_build_object('status', 'cancelled', 'deleted_at', now() + interval '1 minute',
      'updated_at', now() + interval '1 minute')))),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'the phone cancels and deletes the server''s reminder with its whole pulled row'
);
select results_eq(
  $$select status, deleted_at is not null, offset_days, public.pii_decrypt(phone) from public.reminders
    where id = '91000000-0000-4000-8000-000000000002'$$,
  $$values ('cancelled', true, 7, '+48601234567')$$,
  '... which is cancelled and deleted, and otherwise as it was'
);
select is(
  public.sync_push($j${"reminders": [{"id": "90000000-0000-4000-8000-000000000001", "kind": "manual",
    "status": "pending", "body": "Dzień dobry, zmiana terminu.", "sent_at": "2026-12-02T10:00:00+00:00",
    "provider_message_id": "fake", "error": "fake", "updated_at": "2026-12-02T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'the phone edits its pending reminder'
);
reset role;
select results_eq(
  $$select status, provider_message_id, sent_at, error from public.reminders order by id$$,
  $$values ('pending', null::text, null::timestamptz, null::text), ('cancelled', null, null, null),
    ('cancelled', null, null, null)$$,
  '... and never writes the delivery columns'
);

update public.reminders set status = 'sent', sent_at = now(), provider_message_id = 'gw-1',
  updated_at = '2026-12-03T10:00:00Z'
where id = '90000000-0000-4000-8000-000000000001';
set local role authenticated;

select set_config('test.r', public.sync_push($j${"reminders": [{"id": "90000000-0000-4000-8000-000000000001",
  "kind": "manual", "status": "cancelled", "updated_at": "2026-12-04T10:00:00+00:00"}]}$j$)::text, true);
select is(
  current_setting('test.r')::jsonb -> 'stale' -> 'reminders' -> 0 ->> 'status',
  'sent',
  'cancelling a reminder the server sent returns the sent row as stale'
);
select is(current_setting('test.r')::jsonb -> 'rejected', '{}'::jsonb, '... not as rejected');
select is(
  current_setting('test.r')::jsonb -> 'stale' -> 'reminders' -> 0 ->> 'body',
  'Dzień dobry, zmiana terminu.',
  '... decrypted'
);

select is(
  public.sync_push($j${"reminders": [{"id": "92000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001", "kind": "manual", "send_at": "2026-12-05T09:00:00+00:00",
    "phone": "+48601234567", "body": "Test", "status": "pending",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'the phone creates a manual reminder'
);
select is(
  public.sync_push($j${"reminders": [{"id": "92000000-0000-4000-8000-000000000001", "body": "Poprawiony",
    "updated_at": "2026-12-01T11:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'an edit that leaves out status and kind keeps them and is applied'
);
select is(
  (select r ->> 'body' from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'reminders') r
   where r ->> 'id' = '92000000-0000-4000-8000-000000000001'),
  'Poprawiony',
  '... with the new body'
);
select is(
  public.sync_push($j${"reminders": [{"id": "92000000-0000-4000-8000-000000000001", "kind": "due",
    "updated_at": "2026-12-02T10:00:00+00:00"}]}$j$) -> 'stale' -> 'reminders' -> 0 ->> 'kind',
  'manual',
  'changing a reminder''s kind returns the server''s row as stale'
);
select is(
  public.sync_push($j${"reminders": [{"id": "92000000-0000-4000-8000-000000000001", "status": "sent",
    "updated_at": "2026-12-02T10:00:00+00:00"}]}$j$) -> 'stale' -> 'reminders' -> 0 ->> 'status',
  'pending',
  'marking a reminder sent returns the server''s row as stale'
);
select is(
  public.sync_push($j${"reminders": [{"id": "93000000-0000-4000-8000-000000000001",
    "client_id": "10000000-0000-4000-8000-000000000001", "kind": "due", "send_at": "2026-12-05T09:00:00+00:00",
    "phone": "+48601234567", "body": "Test", "status": "pending",
    "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}]}$j$)
    -> 'rejected' -> 'reminders' -> 0 ->> 'code',
  '42501',
  'a new automatic reminder from the phone has no server row, so it is rejected'
);

-- ---------------------------------------------------------------------------
-- profiles: settings only
-- ---------------------------------------------------------------------------

select is(
  public.sync_push($j${"profiles": [{"user_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "business_name": "Nowa nazwa", "work_start": "06:45", "paid_until": "2099-12-31", "sms_balance": 1000,
    "sms_sender_name": "BANK", "deleted_at": "2030-01-01T00:00:00+00:00", "created_at": "2000-01-01T00:00:00+00:00",
    "updated_at": "2030-02-01T00:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a newer profile is applied'
);
reset role;
select results_eq(
  $$select business_name, work_start, paid_until, sms_balance, sms_sender_name, deleted_at, created_at > '2001-01-01'
    from public.profiles where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  $$values ('Nowa nazwa', '06:45'::time,
      (now() at time zone 'Europe/Warsaw')::date + 30, 0, null::text, null::timestamptz, true)$$,
  '... to the caller''s own profile, settings only: the server-owned columns stay'
);
select is(
  (select business_name from public.profiles where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  null,
  '... and never to the user_id the row names'
);
set local role authenticated;
select is(
  public.sync_pull(null) -> 'changes' -> 'profiles' -> 0 ->> 'work_start',
  '06:45:00',
  'work_start is pulled as HH:MM:SS'
);
select set_config('test.r', public.sync_push($j${"profiles": [{"business_name": "Stara",
  "updated_at": "2026-01-01T00:00:00+00:00"}]}$j$)::text, true);
select ok(
  current_setting('test.r')::jsonb -> 'stale' -> 'profiles' -> 0
    @> '{"user_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "business_name": "Nowa nazwa", "owner_name": "Jan Kowalski"}',
  'an older profile comes back as stale, keyed by user_id'
);
select is(
  public.sync_push($j${"profiles": [{"slot_minutes": 0, "updated_at": "2030-03-01T00:00:00+00:00"}]}$j$)
    -> 'rejected' -> 'profiles',
  '[{"id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "code": "23514",
    "message": "new row for relation \"profiles\" violates check constraint \"profiles_slot_minutes_check\""}]'::jsonb,
  'a bad profile is rejected under the caller''s user id'
);
select is(
  public.sync_push($j${"profiles": [{"reminders_enabled": false,
    "updated_at": "2030-04-01T00:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a push can turn automatic reminders off'
);
select is(
  public.sync_pull(null) -> 'changes' -> 'profiles' -> 0 -> 'reminders_enabled',
  'false'::jsonb,
  '... and the pull brings it back'
);
-- An older app sends no reminders_enabled.
select is(
  public.sync_push($j${"profiles": [{"slots_per_day": 5, "updated_at": "2030-05-01T00:00:00+00:00"}]}$j$),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'a later push without the key is not rejected'
);
select ok(
  public.sync_pull(null) -> 'changes' -> 'profiles' -> 0
    @> '{"slots_per_day": 5, "reminders_enabled": false}',
  '... and keeps reminders off'
);

-- ---------------------------------------------------------------------------
-- One bad row never fails the call
-- ---------------------------------------------------------------------------

select set_config('test.r', public.sync_push($j${
  "equipment": [
    {"id": "40000000-0000-4000-8000-000000000005", "client_id": "10000000-0000-4000-8000-000000000005",
     "service_type_id": "30000000-0000-4000-8000-000000000001", "count": 1,
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "40000000-0000-4000-8000-000000000006", "client_id": "10000000-0000-4000-8000-000000000006",
     "service_type_id": "30000000-0000-4000-8000-000000000001",
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "40000000-0000-4000-8000-000000000007", "client_id": "10000000-0000-4000-8000-0000000000ff",
     "service_type_id": "30000000-0000-4000-8000-000000000001",
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "40000000-0000-4000-8000-000000000008", "client_id": "10000000-0000-4000-8000-000000000005",
     "service_type_id": "30000000-0000-4000-8000-000000000001", "count": 0,
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "clients": [
    {"id": "10000000-0000-4000-8000-000000000005", "name": "Anna Nowak", "unknown_key": 1,
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "10000000-0000-4000-8000-000000000006", "name": null,
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "abc", "name": "Zły", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"name": "Bez id", "updated_at": "2026-12-01T10:00:00+00:00"},
    {"id": "10000000-0000-4000-8000-000000000009", "name": "Bez daty"}],
  "appointments": [
    {"id": "50000000-0000-4000-8000-000000000005", "client_id": "10000000-0000-4000-8000-000000000005",
     "starts_at": "2027-01-10T08:00:00+00:00", "status": "rescheduled",
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "trades": [
    {"id": "20000000-0000-4000-8000-000000000002", "template_key": "chimney",
     "created_at": "2026-12-01T10:00:00+00:00", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "client_links": [{"id": "00000000-0000-4000-8000-000000000001"}]
}$j$)::text, true);

select is(current_setting('test.r')::jsonb -> 'stale', '{}'::jsonb, 'a mixed call returns no stale rows');
select results_eq(
  $$select t, r ->> 'id', r ->> 'code'
    from jsonb_each(current_setting('test.r')::jsonb -> 'rejected') e(t, v), jsonb_array_elements(v) r
    order by 1, 2 nulls last$$,
  $$values
    ('appointments', '50000000-0000-4000-8000-000000000005', '23514'),
    ('clients', '10000000-0000-4000-8000-000000000006', '23502'),
    ('clients', '10000000-0000-4000-8000-000000000009', '23502'),
    ('clients', 'abc', '22P02'),
    ('clients', null, '23502'),
    ('equipment', '40000000-0000-4000-8000-000000000006', '23503'),
    ('equipment', '40000000-0000-4000-8000-000000000007', '23503'),
    ('equipment', '40000000-0000-4000-8000-000000000008', '23514'),
    ('trades', '20000000-0000-4000-8000-000000000002', '23505')$$,
  'each bad row is rejected on its own: a newer enum value, nulls, a bad id, a missing parent, a check, a second copy of a default'
);
select ok(
  not exists (select 1 from jsonb_each(current_setting('test.r')::jsonb -> 'rejected') e(t, v),
    jsonb_array_elements(v) r where r ->> 'message' ~ '(Key \(|Failing row)'),
  'rejected messages carry no DETAIL quoting a stored row'
);
select ok(
  (select count(*) = 2 from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' in ('10000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000005'))
  and (select count(*) = 1 from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'equipment') r
   where r ->> 'id' = '40000000-0000-4000-8000-000000000005'),
  '... while the good rows apply, a child listed before its parent included'
);
select is(
  (select count(*)::int from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients')),
  2,
  '... and nothing else was written'
);
select is(
  (select r -> 'reminders_enabled' from jsonb_array_elements(public.sync_pull(null) -> 'changes' -> 'clients') r
   where r ->> 'id' = '10000000-0000-4000-8000-000000000005'),
  'true'::jsonb,
  'S463: a new client pushed without the key has reminders on'
);

-- ---------------------------------------------------------------------------
-- sync_pull
-- ---------------------------------------------------------------------------

select is(
  (select sum(jsonb_array_length(v))::int from jsonb_each(public.sync_pull(now()) -> 'changes') e(t, v)),
  0,
  'since = now() returns nothing, every row here being stamped now()'
);
select is(
  (select sum(jsonb_array_length(v))::int
   from jsonb_each(public.sync_pull(now() - interval '1 microsecond') -> 'changes') e(t, v)),
  (select sum(jsonb_array_length(v))::int from jsonb_each(public.sync_pull(null) -> 'changes') e(t, v)),
  'since just before them returns every row, as since = null does'
);
select is(
  (select sum(jsonb_array_length(v))::int from jsonb_each(public.sync_pull(null) -> 'changes') e(t, v)),
  (select count(*)::int from (
    select id from public.trades union all select id from public.service_types union all
    select id from public.clients union all select id from public.equipment union all
    select id from public.appointments union all select id from public.visits union all
    select id from public.visit_items union all select id from public.devices union all
    select id from public.reminders union all select user_id from public.profiles) x),
  'since = null pulls every row of the caller''s'
);
select ok(
  (public.sync_pull(null) ->> 'server_now')::timestamptz <= now() - interval '5 seconds',
  'server_now trails the oldest open transaction (this one) by the margin'
);
select ok(
  public.sync_pull(null) ->> 'server_now' like '%+00:00'
    and public.sync_pull(null) -> 'changes' -> 'clients' -> 0 ->> 'updated_at' like '%+00:00',
  'timestamps are UTC whatever the session time zone'
);

-- sync_push restores deferred foreign keys for the rest of the transaction.
select is(
  public.sync_push('{}'),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb,
  'an empty push answers with all three keys'
);
reset role;
select lives_ok(
  $$insert into public.equipment (id, user_id, client_id, service_type_id)
    values ('40000000-0000-4000-8000-0000000000dd', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
      '10000000-0000-4000-8000-0000000000dd', '30000000-0000-4000-8000-000000000001');
    delete from public.equipment where id = '40000000-0000-4000-8000-0000000000dd'$$,
  'foreign keys are deferred again after sync_push'
);

select * from finish();
rollback;
