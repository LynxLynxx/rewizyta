-- pgTAP tests for account deletion (supabase/migrations/*_account_deletion.sql):
-- account_deletions, delete_account and delete_account_by_email. Run with
-- `supabase test db`.
--
-- Accounts A, B and C each push one row of every synced table through
-- sync_push. A is deleted the way the delete-account function does it
-- (delete_account as the service role), C the way the operator does it for an
-- e-mail request (delete_account_by_email), and B must come through untouched.
-- Records from before this test (a manual run on the local stack) are left
-- out by `completed_at >= now()`, now() being this transaction's start.
begin;

select plan(38);

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@example.com');

-- One row per table; the id's last digit is the account (a, b, c).
select set_config('test.rows', $j${
  "trades": [{"id": "20000000-0000-4000-8000-00000000000X", "template_key": "chimney",
    "updated_at": "2026-12-01T10:00:00+00:00"}],
  "service_types": [{"id": "30000000-0000-4000-8000-00000000000X",
    "trade_id": "20000000-0000-4000-8000-00000000000X", "cycle_months": 12,
    "template_key": "chimney_inspection", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "clients": [{"id": "10000000-0000-4000-8000-00000000000X", "name": "Jan Kowalski",
    "phone": "+48601234567", "lat": 52.2297, "lng": 21.0122, "updated_at": "2026-12-01T10:00:00+00:00"}],
  "equipment": [{"id": "40000000-0000-4000-8000-00000000000X",
    "client_id": "10000000-0000-4000-8000-00000000000X",
    "service_type_id": "30000000-0000-4000-8000-00000000000X", "label": "Komin kuchnia",
    "updated_at": "2026-12-01T10:00:00+00:00"}],
  "appointments": [{"id": "50000000-0000-4000-8000-00000000000X",
    "client_id": "10000000-0000-4000-8000-00000000000X", "starts_at": "2027-01-10T08:00:00+00:00",
    "updated_at": "2026-12-01T10:00:00+00:00"}],
  "visits": [{"id": "60000000-0000-4000-8000-00000000000X",
    "client_id": "10000000-0000-4000-8000-00000000000X", "done_at": "2026-01-15",
    "appointment_id": "50000000-0000-4000-8000-00000000000X", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "visit_items": [{"id": "70000000-0000-4000-8000-00000000000X",
    "visit_id": "60000000-0000-4000-8000-00000000000X", "equipment_id": "40000000-0000-4000-8000-00000000000X",
    "updated_at": "2026-12-01T10:00:00+00:00"}],
  "devices": [{"id": "80000000-0000-4000-8000-00000000000X", "platform": "android",
    "push_token": "token-1", "updated_at": "2026-12-01T10:00:00+00:00"}],
  "reminders": [{"id": "90000000-0000-4000-8000-00000000000X",
    "client_id": "10000000-0000-4000-8000-00000000000X", "kind": "manual",
    "send_at": "2026-12-05T09:00:00+00:00", "phone": "+48601234567",
    "body": "Dzień dobry, przypominam o przeglądzie.", "status": "pending",
    "updated_at": "2026-12-01T10:00:00+00:00"}],
  "profiles": [{"business_name": "Kominiarstwo Test", "owner_name": "Jan Kowalski",
    "updated_at": "2030-01-01T00:00:00+00:00"}]
}$j$, true);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select public.sync_push(replace(current_setting('test.rows'), 'X"', 'a"')::jsonb);
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);
select public.sync_push(replace(current_setting('test.rows'), 'X"', 'b"')::jsonb);
select set_config('request.jwt.claims', '{"sub":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","role":"authenticated"}', true);
select public.sync_push(replace(current_setting('test.rows'), 'X"', 'c"')::jsonb);
reset role;

-- The tables in public that hold a row of the given user: every table with a
-- user_id column, so a table added later is checked without touching this file.
create function pg_temp.tables_holding(p_user_id uuid) returns text language sql as $$
  -- Materialized, so the count below never runs on a table without user_id.
  with t as materialized (
    select c.table_name::text as name from information_schema.columns c
    where c.table_schema = 'public' and c.column_name = 'user_id'
  )
  select string_agg(t.name, ', ' order by t.name)
  from t
  where (xpath('/row/n/text()', query_to_xml(
    format('select count(*) as n from public.%I where user_id = %L', t.name, p_user_id),
    false, true, '')))[1]::text::int > 0;
$$;

create function pg_temp.user_id_tables() returns text language sql as $$
  select string_agg(table_name::text, ', ' order by table_name)
  from information_schema.columns
  where table_schema = 'public' and column_name = 'user_id';
$$;

create function pg_temp.key_count(p_user_id uuid) returns int language sql as $$
  select count(*)::int from vault.secrets where name = 'pii_key:' || p_user_id;
$$;

-- An independent sha256 (pgcrypto) of the id's text, the expected primary key.
create function pg_temp.id_hash(p_user_id uuid) returns text language sql as $$
  select encode(extensions.digest(p_user_id::text, 'sha256'), 'hex');
$$;

-- Each deleted reminder's status at the moment it was deleted.
create table public.test_deleted_reminders (owner_id uuid, status text);
create function public.test_log_deleted_reminder() returns trigger language plpgsql as $$
begin
  insert into public.test_deleted_reminders values (old.user_id, old.status);
  return old;
end;
$$;
create trigger test_log_deleted_reminder before delete on public.reminders
  for each row execute function public.test_log_deleted_reminder();

-- ---------------------------------------------------------------------------
-- The table and the grants
-- ---------------------------------------------------------------------------

select has_table('public', 'account_deletions', 'account_deletions exists');
select ok(
  (select relrowsecurity and relforcerowsecurity from pg_class where oid = 'public.account_deletions'::regclass),
  'account_deletions has RLS enabled and forced'
);
select is(
  (select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'account_deletions'),
  0,
  'account_deletions has no policy: no API role reaches a row'
);
select ok(
  not bool_or(has_table_privilege(r, 'public.account_deletions', p)),
  'anon and authenticated hold no privilege on account_deletions'
) from unnest(array['anon', 'authenticated']) r,
  unnest(array['select', 'insert', 'update', 'delete', 'truncate']) p;
select ok(
  not bool_or(has_function_privilege(r, f, 'execute')),
  'anon and authenticated cannot execute either deletion function'
) from unnest(array['anon', 'authenticated']) r,
  unnest(array['public.delete_account(uuid, text, timestamptz)',
    'public.delete_account_by_email(text, timestamptz, text)']) f;
select ok(
  bool_and(has_function_privilege('service_role', f, 'execute')),
  'the service role can execute both'
) from unnest(array['public.delete_account(uuid, text, timestamptz)',
  'public.delete_account_by_email(text, timestamptz, text)']) f;
select ok(
  (select bool_and(prosecdef and proconfig = array['search_path=""']) from pg_proc
   where oid in ('public.delete_account(uuid, text, timestamptz)'::regprocedure,
     'public.delete_account_by_email(text, timestamptz, text)'::regprocedure)),
  'both are security definer with an empty search_path'
);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select throws_ok(
  $$select public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '42501', 'permission denied for function delete_account',
  'a signed-in user cannot call delete_account, not even for their own id'
);
select throws_ok(
  $$select public.delete_account_by_email('a@example.com', now())$$,
  '42501', 'permission denied for function delete_account_by_email',
  'nor delete_account_by_email'
);
reset role;
set local role anon;
select throws_ok(
  $$select public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '42501', 'permission denied for function delete_account',
  'anon cannot call delete_account'
);
reset role;

-- ---------------------------------------------------------------------------
-- Before: every account has a row in all ten synced tables
-- ---------------------------------------------------------------------------

-- Against every table with a user_id, so a new one that this file does not seed
-- fails here instead of passing the "after" checks unnoticed.
select is(
  pg_temp.tables_holding(u),
  pg_temp.user_id_tables(),
  'before the deletion the account has a row in every table with a user_id'
) from unnest(array['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'cccccccc-cccc-4ccc-8ccc-cccccccccccc']) u;
select is(
  pg_temp.user_id_tables(),
  'appointments, clients, devices, equipment, profiles, reminders, service_types, trades, visit_items, visits',
  'those are the ten synced tables'
);
select is(pg_temp.key_count(u), 1, 'before the deletion the account has its data key')
from unnest(array['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'cccccccc-cccc-4ccc-8ccc-cccccccccccc']) u;

-- ---------------------------------------------------------------------------
-- A: delete_account, as the delete-account function calls it
-- ---------------------------------------------------------------------------

set local role service_role;
select lives_ok(
  $$select public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'too_expensive')$$,
  'the service role deletes A'
);
reset role;

select is(
  pg_temp.tables_holding('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), null,
  'no table in public with a user_id holds a row of A'
);
select is(pg_temp.key_count('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'A''s data key is gone from Vault');
select results_eq(
  $$select status from public.test_deleted_reminders where owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  $$values ('cancelled')$$,
  'A''s pending reminder was cancelled before it was deleted'
);
select results_eq(
  $$select user_id_hash, reason, requested_at = now(), completed_at >= requested_at from public.account_deletions
    where completed_at >= now()$$,
  $$values (pg_temp.id_hash('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 'too_expensive', true, true)$$,
  'account_deletions holds the sha256 of A''s id, the reason and the times'
);
select ok(
  not exists (select 1 from public.account_deletions d
    where to_jsonb(d)::text ilike '%aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa%'),
  'account_deletions does not hold A''s id'
);
select is(
  (select count(*)::int from auth.users where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  1,
  'delete_account leaves the auth user to the edge function'
);

-- B is untouched.
select is(
  pg_temp.tables_holding('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  pg_temp.user_id_tables(),
  'B still has its row in every synced table'
);
select is(pg_temp.key_count('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'), 1, 'B''s key is still in Vault');
select is(
  (select status from public.reminders where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  'pending',
  'B''s pending reminder is still pending'
);
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);
select is(
  public.sync_pull(null) -> 'changes' -> 'clients' -> 0 ->> 'name',
  'Jan Kowalski',
  'B still decrypts its own data'
);
reset role;

-- A retry (the auth delete failed, the app calls again) is harmless.
set local role service_role;
select lives_ok(
  $$select public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'other')$$,
  'running it again for A succeeds'
);
select throws_ok(
  $$select public.delete_account(null)$$, '22004', 'delete_account: no user id',
  'a null id is refused'
);
reset role;
select results_eq(
  $$select count(*)::int, min(reason) from public.account_deletions where completed_at >= now()$$,
  $$values (1, 'too_expensive')$$,
  'the retry keeps the first account_deletions row'
);

-- The app never called again: the runbook finishes A, half-deleted, by e-mail.
set local role service_role;
select lives_ok(
  $$select public.delete_account_by_email('a@example.com', '2026-12-24')$$,
  'the operator finishes a half-deleted account'
);
reset role;
select is(
  (select count(*)::int from auth.users where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  0,
  'A''s auth user is gone'
);
select results_eq(
  $$select reason, requested_at = now() from public.account_deletions where completed_at >= now()$$,
  $$values ('too_expensive', true)$$,
  'A''s first record stays as it was'
);

-- ---------------------------------------------------------------------------
-- C: delete_account_by_email, the operator's command for an e-mail request
-- ---------------------------------------------------------------------------

set local role service_role;
select throws_ok(
  $$select public.delete_account_by_email('nobody@example.com', now())$$,
  'P0002', 'delete_account_by_email: no account has this address',
  'an address with no account is refused'
);
select lives_ok(
  $$select public.delete_account_by_email(' C@Example.COM ', '2026-11-20T10:00:00Z')$$,
  'the address matches whatever its case and surrounding spaces'
);
reset role;

select is(
  pg_temp.tables_holding('cccccccc-cccc-4ccc-8ccc-cccccccccccc'), null,
  'no table in public with a user_id holds a row of C'
);
select is(pg_temp.key_count('cccccccc-cccc-4ccc-8ccc-cccccccccccc'), 0, 'C''s data key is gone from Vault');
select is(
  (select count(*)::int from auth.users where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  0,
  'the auth user is deleted in the same transaction'
);
select results_eq(
  $$select requested_at, reason from public.account_deletions
    where user_id_hash = pg_temp.id_hash('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$,
  $$values ('2026-11-20T10:00:00Z'::timestamptz, 'e-mail request')$$,
  'C''s record keeps the date the request arrived'
);

select * from finish();
rollback;
