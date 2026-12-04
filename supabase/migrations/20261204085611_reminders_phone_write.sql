SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.reminders_check_phone_write()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
declare
  -- What the phone may change on an automatic reminder, plus the trigger's
  -- column and the two compared separately below.
  v_free constant text[] := array['status', 'updated_at', 'deleted_at', 'server_updated_at', 'phone', 'body'];
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- An upsert of a row that exists goes on to the update, which the rule
    -- below judges; BEFORE INSERT fires before the conflict is known.
    if exists (select 1 from public.reminders where id = new.id) then
      return new;
    end if;
    if new.kind <> 'manual' or new.status not in ('pending', 'cancelled') then
      raise exception 'reminders: the phone creates only manual reminders, pending or cancelled'
        using errcode = '42501';
    end if;
  elsif old.status <> 'pending'
    or new.status not in ('pending', 'cancelled')
    or new.kind <> old.kind then
    raise exception 'reminders: the phone changes only a pending reminder, and only to pending or cancelled'
      using errcode = '42501';
  elsif old.kind <> 'manual' then
    -- Every column but these must keep its value. Values, not which columns
    -- were set: sync_push writes every column the row carries. phone and body
    -- are compared as text, and only when their bytes differ, because sync_push
    -- encrypts them again and pgp ciphertext is salted (case fixes the order;
    -- the parentheses keep its then from ending the if).
    if to_jsonb(new) - v_free is distinct from to_jsonb(old) - v_free
      or (case when new.phone is distinct from old.phone
        then public.pii_decrypt(new.phone) is distinct from public.pii_decrypt(old.phone) else false end)
      or (case when new.body is distinct from old.body
        then public.pii_decrypt(new.body) is distinct from public.pii_decrypt(old.body) else false end) then
      raise exception 'reminders: the phone only cancels or deletes an automatic reminder'
        using errcode = '42501';
    end if;
  end if;
  return new;
end;
$function$;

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
