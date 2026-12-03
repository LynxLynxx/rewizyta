SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.sync_decrypt (
  p_table text,
  p_row   jsonb
)
  RETURNS jsonb
  LANGUAGE sql
  STABLE
  SET search_path TO ''
  AS $function$
  select (p_row - 'server_updated_at') || coalesce(jsonb_object_agg(a.attname,
    case when a.attname in ('lat', 'lng', 'home_lat', 'home_lng')
      then to_jsonb(public.pii_decrypt((p_row ->> a.attname)::bytea)::double precision)
      else to_jsonb(public.pii_decrypt((p_row ->> a.attname)::bytea))
    end), '{}')
  from pg_catalog.pg_attribute a
  where a.attrelid = format('public.%I', p_table)::regclass
    and a.attnum > 0
    and not a.attisdropped
    and a.atttypid = 'pg_catalog.bytea'::pg_catalog.regtype;
$function$;

REVOKE ALL ON FUNCTION "public"."sync_decrypt"(text, jsonb) FROM PUBLIC, "anon", "service_role";

CREATE OR REPLACE FUNCTION public.sync_pull (
  since timestamp with time zone
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  SET "TimeZone" TO 'UTC'
  AS $function$
declare
  v_server_now timestamptz;
  v_query text;
  v_changes jsonb;
begin
  if (select auth.uid()) is null then
    raise exception 'sync_pull: no session' using errcode = '28000';
  end if;
  -- The server_now argument needs every read below to take a snapshot after
  -- the watermark; under repeatable read they would share an older one.
  if pg_catalog.current_setting('transaction_isolation') <> 'read committed' then
    raise exception 'sync_pull: needs read committed, not %',
      pg_catalog.current_setting('transaction_isolation') using errcode = '0A000';
  end if;

  v_server_now := public.sync_watermark();

  -- One statement, so one snapshot: a push committing midway cannot hand the
  -- phone a child without its parent.
  select format('select jsonb_build_object(%s)', string_agg(format(
      '%L, (select coalesce(jsonb_agg(public.sync_decrypt(%L, to_jsonb(t))), ''[]'')
        from public.%I t where $1 is null or t.server_updated_at > $1)',
      t, t, t), ', '))
  into v_query
  from unnest(array[
    'profiles', 'trades', 'service_types', 'clients', 'equipment', 'appointments', 'visits',
    'visit_items', 'devices', 'reminders'
  ]) t;
  execute v_query into v_changes using since;

  return jsonb_build_object('server_now', v_server_now, 'changes', v_changes);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."sync_pull"(timestamp WITH time zone) FROM PUBLIC, "anon", "service_role";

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
begin
  if v_uid is null then
    raise exception 'sync_push: no session' using errcode = '28000';
  end if;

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
      begin
        v_row := v_in || jsonb_build_object('user_id', v_uid);
        v_id := case v_table when 'profiles' then v_uid else (v_row ->> 'id')::uuid end;
        v_updated_at := (v_row ->> 'updated_at')::timestamptz;
        if v_updated_at is null then
          raise exception 'sync_push: updated_at is required' using errcode = '23502';
        end if;

        -- The caller's own row only (RLS): another account's id reads as new,
        -- and its insert fails on the primary key whatever its updated_at.
        execute format('select to_jsonb(t) from public.%I t where t.%I = $1 for no key update',
          v_table, v_key)
        into v_old
        using v_id;

        v_write := null;
        if v_old is null then
          v_write := 'INSERT';
        elsif v_updated_at > (v_old ->> 'updated_at')::timestamptz
          -- reminders_check_phone_write() would refuse these; the phone gets
          -- the server's row instead. A key the row leaves out keeps its value.
          and not (v_table = 'reminders' and (
            v_old ->> 'status' <> 'pending'
            or coalesce(v_row ->> 'status', v_old ->> 'status') not in ('pending', 'cancelled')
            or coalesce(v_row ->> 'kind', v_old ->> 'kind') <> v_old ->> 'kind'))
        then
          v_write := 'UPDATE';
        elsif v_updated_at <> (v_old ->> 'updated_at')::timestamptz then
          -- Older, or a refused reminder change. (Equal: the same write, done.)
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
          if v_cols is null then
            raise exception 'sync_push: nothing in this % row may be written', v_table
              using errcode = '42501';
          end if;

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
        -- SQLERRM, never DETAIL, which can quote a stored row. (A cast error
        -- quotes the caller's own input.)
        v_rejected := v_rejected || jsonb_build_object(v_table,
          coalesce(v_rejected -> v_table, '[]') || jsonb_build_array(jsonb_build_object(
            'id', case v_table when 'profiles' then to_jsonb(v_uid) else v_in -> 'id' end,
            'code', sqlstate,
            'message', sqlerrm)));
      end;
    end loop;
  end loop;

  set constraints all deferred;
  return jsonb_build_object('stale', v_stale, 'rejected', v_rejected);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."sync_push"(jsonb) FROM PUBLIC, "anon", "service_role";

CREATE OR REPLACE FUNCTION public.sync_watermark()
  RETURNS timestamp WITH time zone
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
begin
  if not pg_catalog.pg_has_role('pg_read_all_stats', 'usage') then
    raise exception 'sync_watermark: % cannot see other sessions'' transactions', current_user
      using errcode = '42501';
  end if;
  -- pg_stat_activity is cached for the rest of a transaction once read.
  perform pg_catalog.pg_stat_clear_snapshot();
  return (
    select min(a.xact_start) - interval '5 seconds'
    from pg_catalog.pg_stat_activity a
    where a.datname = pg_catalog.current_database()
  );
end;
$function$;

REVOKE ALL ON FUNCTION "public"."sync_watermark"() FROM PUBLIC, "anon", "service_role";

GRANT EXECUTE ON FUNCTION "public"."sync_decrypt"(text, jsonb) TO "authenticated", "postgres";

GRANT EXECUTE ON FUNCTION "public"."sync_pull"(timestamp WITH time zone) TO "authenticated", "postgres";

GRANT EXECUTE ON FUNCTION "public"."sync_push"(jsonb) TO "authenticated", "postgres";

GRANT EXECUTE ON FUNCTION "public"."sync_watermark"() TO "authenticated", "postgres";
