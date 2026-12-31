-- Fails when a table in `public` lacks enabled and forced RLS, or has a policy
-- that lets every row through (`using (true)` / `with check (true)`)
-- (docs/BACKEND_SCHEMA.md, "Row Level Security"); when `anon` or
-- `authenticated` may execute a function in `public` that is not on the list
-- below (Postgres grants EXECUTE to PUBLIC by default, so a function that
-- forgets its revoke is a Data API endpoint); or when a security definer
-- function in `public` does not pin its search_path. Run against the local
-- database after the migrations; CI's backend job and `melos run db:test` do:
--
--   supabase db query --local -f tool/check_rls.sql
do $$
declare
  v_problems text;
begin
  select string_agg(problem, E'\n' order by problem) into v_problems
  from (
    select format('%s: RLS is not enabled and forced', c.relname) as problem
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not (c.relrowsecurity and c.relforcerowsecurity)
    union all
    select format('%s: policy "%s" is open to every row', tablename, policyname)
    from pg_policies
    where schemaname = 'public'
      and (
        lower(btrim(coalesce(qual, ''), '() ')) = 'true'
        or lower(btrim(coalesce(with_check, ''), '() ')) = 'true'
      )
    union all
    -- What the API roles may call on purpose, by role and signature, so a new
    -- overload or a wider grant fails too. Trigger functions cannot be called.
    select format('%s(%s): %s may execute it', p.proname, pg_catalog.oidvectortypes(p.proargtypes), r.role)
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    cross join (values ('anon'), ('authenticated')) r(role)
    where n.nspname = 'public'
      and p.prorettype not in ('pg_catalog.trigger'::regtype, 'pg_catalog.event_trigger'::regtype)
      and has_function_privilege(r.role, p.oid, 'EXECUTE')
      and (r.role, format('%s(%s)', p.proname, pg_catalog.oidvectortypes(p.proargtypes))) not in (
        -- The keepalive ping (supabase-keepalive.yml) calls it with the publishable key.
        ('anon', 'keepalive()'),
        ('authenticated', 'keepalive()'),
        -- check-reminder-night.yml reads the night's result: fixed text only.
        ('anon', 'reminder_jobs_status()'),
        -- The sync RPCs and the helpers they run as the caller.
        ('authenticated', 'sync_push(jsonb)'),
        ('authenticated', 'sync_pull(timestamp with time zone)'),
        ('authenticated', 'sync_decrypt(text, jsonb)'),
        ('authenticated', 'sync_watermark()'),
        -- The caller's own key only.
        ('authenticated', 'pii_encrypt(text)'),
        ('authenticated', 'pii_decrypt(bytea)')
      )
    union all
    select format('%s(%s): security definer without a fixed search_path',
      p.proname, pg_catalog.oidvectortypes(p.proargtypes))
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prosecdef
      and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')
  ) problems;

  if v_problems is not null then
    raise exception E'RLS check failed:\n%', v_problems;
  end if;
end;
$$;
