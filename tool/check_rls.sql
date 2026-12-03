-- Fails when a table in `public` lacks enabled and forced RLS, or has a policy
-- that lets every row through (`using (true)` / `with check (true)`)
-- (docs/BACKEND_SCHEMA.md, "Row Level Security"). Run against the local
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
  ) problems;

  if v_problems is not null then
    raise exception E'RLS check failed:\n%', v_problems;
  end if;
end;
$$;
