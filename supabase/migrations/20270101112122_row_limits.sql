SET local check_function_bodies = off;

CREATE TABLE "public"."row_counts" (
  "user_id"    uuid                     NOT NULL,
  "entity"     text                     NOT NULL,
  "n"          integer                  NOT NULL,
  "counted_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "row_counts_pkey" PRIMARY KEY (user_id, entity)
);

ALTER TABLE "public"."row_counts"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."row_counts"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."row_counts" FROM "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.count_rows()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_limit constant integer := tg_argv[0]::integer;
  v_n integer;
  v_counted_at timestamptz;
  v_at tid;
  v_purged_at timestamptz;
begin
  -- rewizyta.row_count is where this transaction left the counter: a hint, so a
  -- wrong one finds nothing. Without it every update by key walks all earlier
  -- versions of the row, and a push of 500 rows took 22-35 % longer, not 11-16 %.
  update public.row_counts c set n = c.n + 1
  where c.ctid = nullif(pg_catalog.current_setting('rewizyta.row_count', true), '')::tid
    and c.user_id = new.user_id and c.entity = tg_table_name
  returning c.n, c.counted_at, c.ctid into v_n, v_counted_at, v_at;
  if not found then
    update public.row_counts c set n = c.n + 1
    where c.user_id = new.user_id and c.entity = tg_table_name
    returning c.n, c.counted_at, c.ctid into v_n, v_counted_at, v_at;
    if not found then
      -- The account's first row here; the conflict is a second session's.
      insert into public.row_counts as c (user_id, entity, n) values (new.user_id, tg_table_name, 1)
      on conflict (user_id, entity) do update set n = c.n + 1
      returning c.n, c.counted_at, c.ctid into v_n, v_counted_at, v_at;
    end if;
  end if;
  perform pg_catalog.set_config('rewizyta.row_count', v_at::text, true);

  -- The role setting, not current_user: that is the owner in here, and
  -- security definer does not change the setting.
  if v_n <= v_limit or pg_catalog.current_setting('role') <> 'authenticated' then
    return null;
  end if;

  -- rewizyta.recounted: a count made in a statement of several rows already has
  -- the rows after this one, which add themselves again. So a counter counted in
  -- this transaction is counted again, not refused.
  select max(t.purged_at) into v_purged_at from public.tombstones t
  where t.user_id = new.user_id and t.entity = tg_table_name
    and (t.purged_at > v_counted_at
      or pg_catalog.current_setting('rewizyta.recounted', true) = tg_table_name || new.user_id);
  if v_purged_at is not null then
    -- A later statement, so its snapshot has that purge's deletes.
    execute pg_catalog.format('select count(*) from public.%I where user_id = $1', tg_table_name)
    into v_n using new.user_id;
    update public.row_counts set n = v_n, counted_at = v_purged_at
    where user_id = new.user_id and entity = tg_table_name;
    if v_n <= v_limit then
      perform pg_catalog.set_config('rewizyta.recounted', tg_table_name || new.user_id, true);
      return null;
    end if;
  end if;

  raise exception '%: an account stores at most % rows', tg_table_name, v_limit using errcode = '23514';
end;
$function$;

REVOKE ALL ON FUNCTION "public"."count_rows"() FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.sync_push (
  changes jsonb
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  SET "TimeZone" TO 'UTC'
  AS $function$
declare
  v_uid uuid := (select auth.uid());
  v_table text;
  v_rel regclass;
  v_key text;
  v_encrypted text[];
  v_insertable text[];
  v_updatable text[];
  v_in jsonb;
  v_row jsonb;
  v_id uuid;
  v_updated_at timestamptz;
  v_old jsonb;
  v_write text;
  v_cols text;
  v_stale jsonb := '{}'::jsonb;
  v_rejected jsonb := '{}'::jsonb;
  v_purged jsonb := '{}'::jsonb;
begin
  if v_uid is null then
    raise exception 'sync_push: no session' using errcode = '28000';
  end if;

  -- The pushes of one account run one after the other: each holds row_counts
  -- counters and stored rows until it ends, so two could wait for each other.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_uid::text, 0));

  -- Foreign keys are checked at the end of each row's statement instead of at
  -- commit, so a row whose parent is missing is rejected on its own rather than
  -- failing the call. Tables go parents first, so a parent in the same call is
  -- in place before its children.
  set constraints all immediate;

  foreach v_table in array array[
    'trades', 'service_types', 'clients', 'equipment', 'appointments', 'visits', 'visit_items',
    'reminders', 'devices', 'profiles'
  ] loop
    continue when not changes ? v_table;

    v_rel := format('public.%I', v_table)::regclass;
    v_key := case v_table when 'profiles' then 'user_id' else 'id' end;
    -- server_updated_at is the trigger's.
    select
      coalesce(array_agg(a.attname::text)
        filter (where a.atttypid = 'pg_catalog.bytea'::pg_catalog.regtype), '{}'),
      coalesce(array_agg(a.attname::text)
        filter (where pg_catalog.has_column_privilege(v_rel, a.attnum, 'INSERT')), '{}'),
      coalesce(array_agg(a.attname::text)
        filter (where pg_catalog.has_column_privilege(v_rel, a.attnum, 'UPDATE')), '{}')
    into v_encrypted, v_insertable, v_updatable
    from pg_catalog.pg_attribute a
    where a.attrelid = v_rel and a.attnum > 0 and not a.attisdropped
      and a.attname <> 'server_updated_at';

    for v_in in select jsonb_array_elements(changes -> v_table) loop
      -- Before the block: its handler reads it, so it must be this row's.
      v_write := null;
      begin
        v_row := v_in || jsonb_build_object('user_id', v_uid);
        v_id := case v_table when 'profiles' then v_uid else (v_row ->> 'id')::uuid end;

        -- The caller's own row only (RLS): another account's id reads as new,
        -- and its insert fails on the primary key whatever its updated_at.
        execute format('select to_jsonb(t) from public.%I t where t.%I = $1 for no key update',
          v_table, v_key)
        into v_old
        using v_id;

        -- Purged: the phone deletes its copy. After the lock, so a purge that
        -- held the row has committed and this statement sees its tombstone;
        -- the caller's own tombstones only (RLS).
        if v_old is null and exists (select 1 from public.tombstones where id = v_id) then
          v_purged := v_purged || jsonb_build_object(v_table,
            coalesce(v_purged -> v_table, '[]') || to_jsonb(v_id));
          continue;
        end if;

        v_updated_at := (v_row ->> 'updated_at')::timestamptz;
        if v_updated_at is null then
          raise exception 'sync_push: updated_at is required' using errcode = '23502';
        end if;

        if v_old is null then
          v_write := 'INSERT';
        elsif v_updated_at > (v_old ->> 'updated_at')::timestamptz then
          v_write := 'UPDATE';
        elsif v_updated_at <> (v_old ->> 'updated_at')::timestamptz then
          -- Older. (Equal: the same write, done.)
          v_stale := v_stale || jsonb_build_object(v_table,
            coalesce(v_stale -> v_table, '[]') || jsonb_build_array(public.sync_decrypt(v_table, v_old)));
        end if;

        if v_write is not null then
          -- Personal data in: the ciphertext goes into the row as bytea's text
          -- form, which jsonb_populate_record reads back.
          select v_row || coalesce(jsonb_object_agg(c, public.pii_encrypt(
              case when c in ('lat', 'lng', 'home_lat', 'home_lng')
                then (v_row ->> c)::double precision::text
                else v_row ->> c
              end)::text), '{}')
          into v_row
          from unnest(v_encrypted) c
          where v_row ? c;

          select string_agg(format('%I', c), ', ')
          into v_cols
          from unnest(case v_write when 'INSERT' then v_insertable else v_updatable end) c
          where v_row ? c;

          if v_write = 'INSERT' then
            execute format(
              'insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)',
              v_table, v_cols)
            using v_row;
          else
            execute format(
              'update public.%1$I t set (%2$s) = (select %2$s from jsonb_populate_record(null::public.%1$I, $1))
               where t.%3$I = $2',
              v_table, v_cols, v_key)
            using v_row, v_id;
          end if;
        end if;
      exception when others then
        if v_write = 'UPDATE' and v_table = 'reminders' and sqlstate = '42501' then
          -- reminders_check_phone_write() refused the change (the grants
          -- cannot: v_cols holds granted columns only). The phone gets the
          -- server's row instead, as for an older one.
          v_stale := v_stale || jsonb_build_object(v_table,
            coalesce(v_stale -> v_table, '[]') || jsonb_build_array(public.sync_decrypt(v_table, v_old)));
        else
          -- SQLERRM, never DETAIL, which can quote a stored row. (A cast error
          -- quotes the caller's own input.)
          v_rejected := v_rejected || jsonb_build_object(v_table,
            coalesce(v_rejected -> v_table, '[]') || jsonb_build_array(jsonb_build_object(
              'id', case v_table when 'profiles' then to_jsonb(v_uid) else v_in -> 'id' end,
              'code', sqlstate,
              'message', sqlerrm)));
        end if;
      end;
    end loop;
  end loop;

  set constraints all deferred;
  return jsonb_build_object('stale', v_stale, 'rejected', v_rejected, 'purged', v_purged);
end;
$function$;

ALTER TABLE "public"."row_counts"
  ADD CONSTRAINT "row_counts_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE TRIGGER count_rows
  AFTER INSERT ON public.appointments
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('50000');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.clients
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('5000');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.devices
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('100');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.equipment
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('20000');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.reminders
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('100000');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.service_types
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('500');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.trades
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('50');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.visit_items
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('100000');

CREATE TRIGGER count_rows
  AFTER INSERT ON public.visits
  FOR EACH ROW
  EXECUTE FUNCTION public.count_rows('50000');

GRANT EXECUTE ON FUNCTION "public"."count_rows"() TO "postgres";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."row_counts" TO "postgres";

-- The rows stored so far. counted_at = now() is right: creating the triggers
-- waited for a running purge, and holds their tables until this commits.
insert into public.row_counts (user_id, entity, n)
select user_id, 'clients', count(*) from public.clients group by user_id
union all
select user_id, 'equipment', count(*) from public.equipment group by user_id
union all
select user_id, 'visits', count(*) from public.visits group by user_id
union all
select user_id, 'appointments', count(*) from public.appointments group by user_id
union all
select user_id, 'visit_items', count(*) from public.visit_items group by user_id
union all
select user_id, 'service_types', count(*) from public.service_types group by user_id
union all
select user_id, 'trades', count(*) from public.trades group by user_id
union all
select user_id, 'devices', count(*) from public.devices group by user_id
union all
select user_id, 'reminders', count(*) from public.reminders group by user_id;
