-- pgTAP tests for the access rules of everything in `public`, read from the
-- database catalog, so a new table or function is covered the day it is added
-- (docs/BACKEND_SCHEMA.md, "Row Level Security"). Run with `supabase test db`.
--
-- A failing test names the objects it is about. Something new that is meant to
-- be reachable goes on the list in the test, on purpose and in review.
begin;

select plan(9);

-- What a role of the API may do on an object: every grant to PUBLIC, to anon,
-- to authenticated, or to a role one of them is a member of.
create function pg_temp.api_grants(p_acl aclitem[]) returns table (grantee text, privileges text)
language sql stable as $$
  select coalesce(r.rolname::text, 'public'), string_agg(distinct g.privilege_type, ', ' order by g.privilege_type)
  from pg_catalog.aclexplode(p_acl) g
  left join pg_catalog.pg_roles r on r.oid = g.grantee
  where r.oid is null or pg_catalog.pg_has_role('anon', r.oid, 'member')
    or pg_catalog.pg_has_role('authenticated', r.oid, 'member')
  group by 1;
$$;

-- ---------------------------------------------------------------------------
-- S401: row-level security and policies
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(relname, ', ' order by relname) from pg_class
   where relnamespace = 'public'::regnamespace and relkind in ('r', 'p')
     and not (relrowsecurity and relforcerowsecurity)),
  null,
  'every table has row-level security enabled and forced'
);

-- Tables with a user_id that a signed-in user can read or write, and what is
-- wrong with their policies. A table they can only read may have a policy for
-- select, which takes no with check.
select is(
  (select string_agg(t.relname, ', ' order by t.relname)
   from (
     select c.oid, c.relname,
       has_any_column_privilege('authenticated', c.oid, 'insert, update')
         or has_table_privilege('authenticated', c.oid, 'delete') as writes
     from pg_class c
     where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
       and exists (select from pg_attribute where attrelid = c.oid and attname = 'user_id' and not attisdropped)
       and (has_any_column_privilege('authenticated', c.oid, 'select, insert, update')
         or has_table_privilege('authenticated', c.oid, 'delete'))
   ) t
   where (select count(*) from pg_policy where polrelid = t.oid) <> 1
     or not exists (
       select from pg_policy p
       where p.polrelid = t.oid
         and p.polroles = array['authenticated'::regrole::oid]
         and pg_get_expr(p.polqual, p.polrelid) = '(user_id = ( SELECT auth.uid() AS uid))'
         and case when p.polcmd = 'r' and not t.writes then p.polwithcheck is null
           else p.polcmd = '*'
             and pg_get_expr(p.polwithcheck, p.polrelid) = '(user_id = ( SELECT auth.uid() AS uid))' end
     )),
  null,
  'every table of a user''s rows has one policy, for authenticated, on user_id = auth.uid()'
);

-- ---------------------------------------------------------------------------
-- S402: privileges on tables, views, sequences and their columns
-- ---------------------------------------------------------------------------

create temporary table expected_grants (object text, grantee text, privileges text) on commit drop;
insert into expected_grants
-- The synced tables: a signed-in user reads and writes, and never deletes,
-- because deletes are soft.
select t, 'authenticated', 'INSERT, SELECT, UPDATE'
from unnest(array['appointments', 'clients', 'devices', 'equipment', 'service_types', 'trades', 'visit_items',
  'visits']) t
union all
-- Read only. What the phone writes on the first two goes by column, below; the
-- nightly purge writes tombstones.
select t, 'authenticated', 'SELECT' from unnest(array['profiles', 'reminders', 'tombstones']) t
union all
-- The user's settings, never what the server owns (paid_until, sms_balance,
-- sms_sender_name). Sign-up makes the row, so there is no insert.
select 'profiles.' || c, 'authenticated', 'UPDATE'
from unnest(array['business_name', 'owner_name', 'phone', 'sms_template', 'reminder_offsets_days',
  'reminders_enabled', 'timezone', 'home_lat', 'home_lng', 'work_start', 'work_end', 'slots_per_day',
  'slot_minutes', 'travel_speed_kmh', 'route_mode', 'updated_at']) c
union all
-- Everything but the delivery columns (provider_message_id, sent_at, error).
select 'reminders.' || c, 'authenticated', 'INSERT, UPDATE'
from unnest(array['id', 'user_id', 'client_id', 'kind', 'equipment_id', 'appointment_id', 'due_on',
  'offset_days', 'send_at', 'phone', 'body', 'status', 'created_at', 'updated_at', 'deleted_at']) c;

create temporary view actual_grants as
select c.relname::text as object, g.grantee, g.privileges
from pg_class c
cross join pg_temp.api_grants(
  coalesce(c.relacl, acldefault(case when c.relkind = 'S' then 's' else 'r' end::"char", c.relowner))) g
where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
union all
select c.relname || '.' || a.attname, g.grantee, g.privileges
from pg_class c
join pg_attribute a on a.attrelid = c.oid and not a.attisdropped
cross join pg_temp.api_grants(a.attacl) g
where c.relnamespace = 'public'::regnamespace;

select is(
  (select string_agg(format('%s: %s has %s', object, grantee, privileges), '; ' order by object, grantee)
   from (select * from actual_grants except select * from expected_grants) x),
  null,
  'anon, authenticated and public hold no table privilege that is not on the list'
);
select is(
  (select string_agg(format('%s: %s lacks %s', object, grantee, privileges), '; ' order by object, grantee)
   from (select * from expected_grants except select * from actual_grants) x),
  null,
  '... and every one on the list'
);

-- ---------------------------------------------------------------------------
-- S403: who may execute a function
-- ---------------------------------------------------------------------------

create temporary table expected_callers (signature text, caller text) on commit drop;
insert into expected_callers values
  -- The scheduled workflows call these two with the publishable key.
  ('keepalive()', 'anon'),
  ('keepalive()', 'authenticated'),
  ('keepalive()', 'service_role'),
  ('reminder_jobs_status()', 'anon'),
  -- The sync, and the helpers it runs as the caller.
  ('sync_push(jsonb)', 'authenticated'),
  ('sync_pull(timestamp with time zone)', 'authenticated'),
  ('sync_decrypt(text, jsonb)', 'authenticated'),
  ('sync_watermark()', 'authenticated'),
  ('pii_encrypt(text)', 'authenticated'),
  ('pii_decrypt(bytea)', 'authenticated'),
  -- The edge functions and the operator: they name an account or a waitlist
  -- address, so the service role only.
  ('pii_encrypt_for(uuid, text)', 'service_role'),
  ('pii_decrypt_for(uuid, bytea)', 'service_role'),
  ('delete_account(uuid, text, timestamp with time zone)', 'service_role'),
  ('delete_account_by_email(text, timestamp with time zone, text)', 'service_role'),
  ('due_reminder_accounts()', 'service_role'),
  ('due_reminders_to_create(uuid, timestamp with time zone)', 'service_role'),
  ('create_due_reminders(uuid, jsonb)', 'service_role'),
  ('settle_due_sms()', 'service_role'),
  ('claim_due_sms(boolean)', 'service_role'),
  ('finish_due_sms(uuid, text, text)', 'service_role'),
  ('release_due_sms(uuid)', 'service_role'),
  ('record_sms_delivery(uuid, text, text)', 'service_role'),
  ('redeem_promo(uuid, text)', 'service_role'),
  ('rate_limit_hit(text, integer, interval)', 'service_role'),
  ('waitlist_signup(text, text, text, jsonb, text, boolean)', 'service_role'),
  ('waitlist_confirm(text)', 'service_role'),
  ('waitlist_unsubscribe(text)', 'service_role'),
  ('waitlist_claim_launch_mail()', 'service_role'),
  ('waitlist_release_launch_mail(uuid)', 'service_role'),
  ('waitlist_email_hash(text)', 'service_role'),
  ('waitlist_promo_code()', 'service_role'),
  ('waitlist_random_token()', 'service_role');
-- Trigger functions. Postgres refuses to run one outside a trigger.
insert into expected_callers
select f, r
from unnest(array['set_server_updated_at()', 'reminders_check_phone_write()', 'tombstone_purged_row()']) f,
  unnest(array['anon', 'authenticated', 'service_role']) r;

-- has_function_privilege counts what a role gets through PUBLIC.
create temporary view actual_callers as
select format('%s(%s)', p.proname, oidvectortypes(p.proargtypes)) as signature, r as caller, p.prosecdef
from pg_proc p, unnest(array['anon', 'authenticated', 'service_role']) r
where p.pronamespace = 'public'::regnamespace and has_function_privilege(r, p.oid, 'execute');

select is(
  (select string_agg(format('%s: %s', signature, caller), '; ' order by signature, caller)
   from (select signature, caller from actual_callers except select * from expected_callers) x),
  null,
  'no function can be executed by a role that is not on the list'
);
select is(
  (select string_agg(format('%s: %s', signature, caller), '; ' order by signature, caller)
   from (select * from expected_callers except select signature, caller from actual_callers) x),
  null,
  '... and every one on the list can'
);

-- ---------------------------------------------------------------------------
-- S404: security definer
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(oid::regprocedure::text, '; ' order by oid::regprocedure::text) from pg_proc
   where pronamespace = 'public'::regnamespace and prosecdef
     and not coalesce('search_path=""' = any (proconfig), false)),
  null,
  'every security definer function has an empty search_path'
);

create temporary table expected_definers (signature text, caller text) on commit drop;
insert into expected_definers values
  -- Stamps the one row of a table nobody else may write; takes no input.
  ('keepalive()', 'anon'),
  ('keepalive()', 'authenticated'),
  -- Reads the job history and the names of two Vault entries; takes no input
  -- and answers with fixed text.
  ('reminder_jobs_status()', 'anon'),
  -- Read the key in Vault, and only the one of auth.uid().
  ('pii_encrypt(text)', 'authenticated'),
  ('pii_decrypt(bytea)', 'authenticated'),
  -- Sees when other sessions' transactions started; takes no input and returns
  -- one time.
  ('sync_watermark()', 'authenticated');

select is(
  (select string_agg(format('%s: %s', signature, caller), '; ' order by signature, caller)
   from (select signature, caller from actual_callers where prosecdef and caller <> 'service_role'
     except select * from expected_definers) x),
  null,
  'no other security definer function can be executed by a user or without a session'
);
select is(
  (select string_agg(format('%s: %s', signature, caller), '; ' order by signature, caller)
   from (select * from expected_definers except
     select signature, caller from actual_callers where prosecdef) x),
  null,
  '... and the list holds nothing else'
);

select * from finish();
rollback;
