SET local check_function_bodies = off;

CREATE TABLE "public"."tombstones" (
  "id"        uuid                     NOT NULL,
  "user_id"   uuid                     NOT NULL,
  "entity"    text                     NOT NULL,
  "purged_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "tombstones_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."tombstones"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."tombstones"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."tombstones" FROM "anon";

CREATE OR REPLACE FUNCTION public.delete_account (
  p_user_id      uuid,
  p_reason       text                     DEFAULT NULL::text,
  p_requested_at timestamp with time zone DEFAULT now()
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_email text;
begin
  if p_user_id is null then
    raise exception 'delete_account: no user id' using errcode = '22004';
  end if;

  select email into v_email from auth.users where id = p_user_id;

  -- Nothing goes out for an account that is gone. An M6 sender holding one of
  -- these rows is waited for.
  update public.reminders set status = 'cancelled'
  where user_id = p_user_id and status = 'pending';

  delete from vault.secrets where name = 'pii_key:' || p_user_id;

  -- Every user_id references auth.users on delete cascade, so this also
  -- hard-deletes the user's rows in every synced table, and GoTrue's sessions
  -- and refresh tokens. Before the audit purge: GoTrue writes an entry in a
  -- transaction that touches these rows (a login, a refresh), so one already
  -- running makes this wait and is committed by the time the purge reads, and
  -- one that starts later fails on the deleted rows.
  delete from auth.users where id = p_user_id;

  -- The audit log names a user by id and by address: actor_id and
  -- actor_username on the user's own events (sign-up, login, token refresh,
  -- password change, logout), traits.user_id and traits.user_email on the
  -- admin API's. An entry goes when any string in its payload, at any depth,
  -- is the id or the address in any case, so a key GoTrue adds later is
  -- covered too; an empty address matches nothing. It scans the whole table,
  -- which has no index on the payload. The nightly purge_deleted() keeps the
  -- table to 30 days and catches an entry written without touching the user's
  -- rows.
  delete from auth.audit_log_entries e
  where exists (
    select 1 from jsonb_path_query(e.payload::jsonb, 'strict $.**') v
    where jsonb_typeof(v) = 'string'
      and lower(v #>> '{}') in (p_user_id::text, nullif(lower(v_email), ''))
  );

  insert into public.account_deletions (user_id_hash, requested_at, completed_at, reason)
  values (
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_user_id::text, 'UTF8')), 'hex'),
    p_requested_at,
    pg_catalog.clock_timestamp(),
    p_reason
  )
  on conflict (user_id_hash) do nothing;
end;
$function$;

CREATE OR REPLACE FUNCTION public.purge_deleted()
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  select pg_catalog.set_config('rewizyta.purging', 'on', true);
  delete from public.clients where deleted_at < now() - interval '30 days';
  delete from public.equipment where deleted_at < now() - interval '30 days';
  delete from public.appointments where deleted_at < now() - interval '30 days';
  delete from public.visits where deleted_at < now() - interval '30 days';
  delete from public.visit_items where deleted_at < now() - interval '30 days';
  delete from public.reminders
  where deleted_at < now() - interval '30 days' or send_at < now() - interval '12 months';
  delete from public.devices where deleted_at < now() - interval '30 days';
  delete from public.service_types s
  where s.deleted_at < now() - interval '30 days'
    and not exists (
      select 1 from public.equipment e where e.user_id = s.user_id and e.service_type_id = s.id
    );
  delete from public.trades where deleted_at < now() - interval '30 days';
  delete from auth.audit_log_entries where created_at < now() - interval '30 days';
  select pg_catalog.set_config('rewizyta.purging', 'off', true);
$function$;

REVOKE ALL ON FUNCTION "public"."purge_deleted"() FROM PUBLIC, "anon", "authenticated", "service_role";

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
  v_purged jsonb;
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
  -- phone a child without its parent, and a purge committing midway cannot put
  -- a row in both changes and purged. A tombstone's purged_at is its purge's
  -- now(), like server_updated_at, so server_now covers it the same way; a null
  -- since (a phone with nothing yet) gets none.
  select format('select jsonb_build_object(%s), (select coalesce(jsonb_object_agg(p.entity, p.ids), ''{}'')
      from (select entity, jsonb_agg(id order by id) ids from public.tombstones
        where purged_at > $1 group by entity) p)', string_agg(format(
      '%L, (select coalesce(jsonb_agg(public.sync_decrypt(%L, to_jsonb(t))), ''[]'')
        from public.%I t where $1 is null or t.server_updated_at > $1)',
      t, t, t), ', '))
  into v_query
  from unnest(array[
    'profiles', 'trades', 'service_types', 'clients', 'equipment', 'appointments', 'visits',
    'visit_items', 'devices', 'reminders'
  ]) t;
  execute v_query into v_changes, v_purged using since;

  return jsonb_build_object('server_now', v_server_now, 'changes', v_changes, 'purged', v_purged);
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
  return jsonb_build_object('stale', v_stale, 'rejected', v_rejected, 'purged', v_purged);
end;
$function$;

CREATE OR REPLACE FUNCTION public.tombstone_purged_row()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
begin
  insert into public.tombstones (id, user_id, entity)
  values (old.id, old.user_id, tg_table_name)
  on conflict (id) do nothing;
  return null;
end;
$function$;

ALTER TABLE "public"."tombstones"
  ADD CONSTRAINT "tombstones_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

CREATE INDEX appointments_client_id_idx ON public.appointments USING btree (client_id);

CREATE INDEX reminders_appointment_id_idx ON public.reminders USING btree (appointment_id);

CREATE INDEX reminders_client_id_idx ON public.reminders USING btree (client_id);

CREATE INDEX reminders_equipment_id_idx ON public.reminders USING btree (equipment_id);

CREATE INDEX tombstones_user_id_purged_at_idx ON public.tombstones USING btree (user_id, purged_at);

CREATE INDEX visit_items_equipment_id_idx ON public.visit_items USING btree (equipment_id);

CREATE INDEX visits_appointment_id_idx ON public.visits USING btree (appointment_id);

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.appointments
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.clients
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.devices
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.equipment
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.reminders
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.service_types
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.trades
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.visit_items
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE TRIGGER tombstone_purged_row
  AFTER DELETE ON public.visits
  FOR EACH ROW
  WHEN ((current_setting('rewizyta.purging'::text, true) = 'on'::text))
  EXECUTE FUNCTION public.tombstone_purged_row();

CREATE POLICY "tombstones: own rows" ON "public"."tombstones"
  FOR SELECT
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)));

GRANT EXECUTE ON FUNCTION "public"."purge_deleted"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."tombstone_purged_row"() TO PUBLIC, "anon", "authenticated", "postgres", "service_role";

REVOKE ALL ON TABLE "public"."tombstones" FROM "authenticated";

GRANT SELECT ON TABLE "public"."tombstones" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."tombstones" TO "postgres", "service_role";

SELECT cron.schedule_in_database('purge-deleted', '0 3 * * *', 'select public.purge_deleted()', 'postgres', NULL, true);
