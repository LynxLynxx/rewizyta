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

select plan(45);

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@example.com'),
  -- An empty address, which must not match every empty string in the audit log.
  ('ffffffff-ffff-4fff-8fff-ffffffffffff', '');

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

-- A tombstone per account, as an earlier nightly purge leaves them: they go
-- with the account too.
insert into public.tombstones (id, user_id, entity) values
  ('a0000000-0000-4000-8000-00000000000a', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'clients'),
  ('a0000000-0000-4000-8000-00000000000b', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'clients'),
  ('a0000000-0000-4000-8000-00000000000c', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'clients');

-- A used promo code per account: that row goes with the account too.
insert into public.promo_redemptions (user_id) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc');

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

-- Supabase Auth's audit log, in the shapes GoTrue writes (checked locally on
-- 2026-12-03): the user's own events carry actor_id and actor_username, the
-- admin API's carry traits.user_id and traits.user_email. A has four entries
-- (two with the address in upper case, one of them naming only the address), B two,
-- C one, and three entries name none of them but look alike.
insert into auth.audit_log_entries (id, payload, created_at, ip_address)
select gen_random_uuid(), p::json, now(), '' from unnest(array[
  '{"action":"login","actor_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","actor_username":"a@example.com","log_type":"account","traits":{"provider":"email"}}',
  '{"action":"token_refreshed","actor_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","actor_username":"A@example.com","log_type":"token"}',
  '{"action":"user_modified","actor_id":"00000000-0000-0000-0000-000000000000","actor_username":"service_role","traits":{"user_email":"a@example.com","user_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","user_phone":""}}',
  '{"action":"user_invited","actor_id":"00000000-0000-0000-0000-000000000000","actor_username":"service_role","traits":{"user_email":"A@EXAMPLE.COM"}}',
  '{"action":"login","actor_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","actor_username":"b@example.com","log_type":"account"}',
  '{"action":"user_modified","actor_id":"00000000-0000-0000-0000-000000000000","actor_username":"service_role","traits":{"user_email":"b@example.com","user_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","user_phone":""}}',
  '{"action":"login","actor_id":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","actor_username":"c@example.com","log_type":"account"}',
  '{"action":"login","actor_id":"dddddddd-dddd-4ddd-8ddd-dddddddddddd","actor_username":"ba@example.com","log_type":"account"}',
  '{"action":"login","actor_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa-x","actor_username":"service_role","log_type":"account"}',
  '{"action":"user_modified","actor_id":"00000000-0000-0000-0000-000000000000","actor_username":"service_role","traits":{"note":"x-aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"}}'
]) p;

-- Supabase Auth's sign-in records: two of A's, one that links to A, one of B's.
insert into auth.flow_state (id, user_id, linking_target_id, provider_type, authentication_method)
select gen_random_uuid(), u::uuid, l::uuid, 'email', 'recovery'
from (values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null), ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null),
  (null, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', null)) f(u, l);

-- Audit entries naming the user, by a plain text search of the payload for the
-- quoted id or address in any case: independent of the function's own match.
create function pg_temp.audit_naming(p_user_id uuid, p_email text) returns int language sql as $$
  select count(*)::int from auth.audit_log_entries
  where payload::text ilike '%"' || p_user_id || '"%' or payload::text ilike '%"' || p_email || '"%';
$$;

create function pg_temp.audit_look_alikes() returns int language sql as $$
  select count(*)::int from auth.audit_log_entries
  where payload ->> 'actor_username' = 'ba@example.com'
    or payload ->> 'actor_id' = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa-x'
    or payload -> 'traits' ->> 'note' = 'x-aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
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
  'appointments, clients, devices, equipment, profiles, promo_redemptions, reminders, row_counts, service_types, tombstones, trades, visit_items, visits',
  'those are the ten synced tables, tombstones, row_counts and promo_redemptions'
);
select is(pg_temp.key_count(u), 1, 'before the deletion the account has its data key')
from unnest(array['aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'cccccccc-cccc-4ccc-8ccc-cccccccccccc']) u;
select is(pg_temp.audit_naming(u, e), n, format('before the deletion the audit log names %s %s times', e, n))
from (values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'a@example.com', 4),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, 'c@example.com', 1)) t (u, e, n);

-- ---------------------------------------------------------------------------
-- A: delete_account, as the delete-account function calls it
-- ---------------------------------------------------------------------------

set local role service_role;
select is(
  public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'too_expensive'),
  'a@example.com',
  'the service role deletes A and gets its address'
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
  0,
  'delete_account deletes the auth user in the same transaction'
);
select is(
  pg_temp.audit_naming('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'), 0,
  'no audit entry names A''s id or address, in any case or key'
);
select results_eq(
  $$select user_id::text from auth.flow_state
    where coalesce(user_id, linking_target_id)
      in ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  $$values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  'S420: no sign-in record holds A''s id, B''s stays'
);
-- F has an empty address; deleting it must not take every entry holding "".
set local role service_role;
select is(
  public.delete_account('ffffffff-ffff-4fff-8fff-ffffffffffff'),
  null,
  'a user with an empty address is deleted and gives no address'
);
reset role;
select is(pg_temp.audit_look_alikes(), 3, 'entries that only look like A''s stay');

-- B is untouched, its admin entry with "user_phone":"" included.
select is(
  pg_temp.audit_naming('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com'), 2,
  'B''s audit entries stay'
);
select is(
  pg_temp.tables_holding('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  pg_temp.user_id_tables(),
  'B still has its row in every synced table and its tombstone'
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

-- A retry (the answer was lost, the app calls again) is harmless.
set local role service_role;
select is(
  public.delete_account('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'other'),
  null,
  'running it again for A succeeds and gives no address'
);
-- After the check of this transaction's account_deletions rows: it adds one.
select is(
  public.delete_account('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'),
  null,
  'an unknown id gives no address'
);
select throws_ok(
  $$select public.delete_account(null)$$, '22004', 'delete_account: no user id',
  'a null id is refused'
);
reset role;
select results_eq(
  $$select count(*)::int, min(reason) from public.account_deletions
    where user_id_hash = pg_temp.id_hash('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  $$values (1, 'too_expensive')$$,
  'the retry keeps the first account_deletions row'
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
select is(
  pg_temp.audit_naming('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@example.com'), 0,
  'no audit entry names C'
);
select results_eq(
  $$select requested_at, reason from public.account_deletions
    where user_id_hash = pg_temp.id_hash('cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$,
  $$values ('2026-11-20T10:00:00Z'::timestamptz, 'email_request')$$,
  'C''s record keeps the date the request arrived'
);

-- The reason is a code: free text could carry personal data, and this table is
-- kept for good.
select throws_ok(
  $$insert into public.account_deletions (user_id_hash, requested_at, completed_at, reason)
    values ('test', now(), now(), 'Przechodzę do Jana Kowalskiego')$$,
  '23514', null,
  'account_deletions refuses a reason that is not one of the codes'
);

select * from finish();
rollback;
