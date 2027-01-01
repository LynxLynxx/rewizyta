-- Stamps the server's clock on every write, whatever the payload says, so
-- sync_pull can hand out the rows changed since a client's last pull.
-- now() is the transaction's start time.
--
-- Also the limit on a stored row: the phone writes at most 20 kB (20,480 bytes,
-- personal data as ciphertext). Checked in the trigger, so it holds for every
-- write by `authenticated`; the server's own writes pass, whatever the size. A
-- deletion always goes through: over the limit, only deleted_at and updated_at
-- are taken and the stored row keeps the rest. The message holds nothing of the
-- row, because sync_push hands it back.
create function public.set_server_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user = 'authenticated' and pg_catalog.pg_column_size(new) > 20480 then
    if tg_op = 'INSERT' or new.deleted_at is null then
      raise exception 'the row is larger than 20 kB' using errcode = '23514';
    end if;
    new := jsonb_populate_record(old,
      jsonb_build_object('deleted_at', new.deleted_at, 'updated_at', new.updated_at));
  end if;
  new.server_updated_at := now();
  return new;
end;
$$;

-- The phone's limits on reminders (docs/BACKEND_SCHEMA.md, "reminders"): it
-- creates only manual ones (pending, or already cancelled offline) and changes
-- a reminder only while it is pending: a manual one to edit it or cancel it, an
-- automatic one only to cancel or (soft-)delete it. The server owns delivery and
-- its own messages. Enforced here rather than in sync_push alone, because
-- sync_push runs as the caller and the caller holds the same grants through the
-- Data API; sync_push hands a refused change back as stale. The server's own
-- roles (service_role, postgres) pass.
create function public.reminders_check_phone_write()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

-- The limit on how many rows of one table an account stores (synced_triggers.sql
-- holds the numbers). Counts every insert into row_counts, whoever writes, and
-- refuses only the phone's insert over the limit. After insert, so an upsert
-- that updates and an insert that does nothing are not counted. The purge does
-- not lower a counter (so it never waits for one and cannot deadlock with a
-- push): a counter over its limit is counted again here when a newer purge
-- removed rows of that account and table. Security definer: row_counts has no
-- grants. The message holds nothing of the row, because sync_push hands it back.
--
-- Lock order with delete_account: the foreign key from the row to auth.users is
-- checked first (RI_ConstraintTrigger_* sorts before count_rows), so whoever
-- holds a counter already holds that account's row.
create function public.count_rows()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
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
$$;

-- ---------------------------------------------------------------------------
-- sync_push / sync_pull: how the phone syncs (docs/BACKEND_SCHEMA.md, "Sync
-- support in Postgres", which holds the wire contract). Both run as the caller,
-- so RLS and the column grants apply inside them, as they do on the Data API.
-- ---------------------------------------------------------------------------

-- A stored row in its wire form. Every bytea column of a synced table is
-- pii_encrypt() ciphertext (synced_tables.sql): it comes out as plain text, the
-- encrypted coordinates as numbers. server_updated_at stays on the server.
-- p_row is to_jsonb() of the row; sync_pull and sync_push's stale rows use it.
-- The coordinate list is repeated in sync_push's encryption; keep them equal.
create function public.sync_decrypt(p_table text, p_row jsonb)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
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
$$;

-- sync_pull's server_now: the start of the oldest transaction still open in
-- this database, less 5 seconds. A row is stamped with its writer's
-- transaction start (set_server_updated_at), so no row a pull cannot see yet is
-- stamped at or before it; the margin covers the moment between a statement's
-- arrival, which fixes now(), and its backend publishing xact_start. The
-- argument is in docs/BACKEND_SCHEMA.md. Security definer because only
-- pg_read_all_stats sees other sessions' xact_start; without it this raises
-- rather than return a time that would skip rows. Reads no user data.
create function public.sync_watermark()
returns timestamptz
language plpgsql
volatile
security definer
set search_path = ''
as $$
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
$$;

-- Every row of the caller's changed since `since` (null: all), soft-deleted
-- ones included, personal data decrypted, keyed by table, and the server_now to
-- send as the next `since`. Call it with POST (supabase .rpc()), which runs it
-- read-write under read committed.
create function public.sync_pull(since timestamptz)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
set timezone = 'UTC'
as $$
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
$$;

-- Applies the phone's outbox: {"<table>": [<row>, ...]} in, {"stale": …,
-- "rejected": …, "purged": …} out. Each row on its own (a savepoint per row), last write
-- wins on updated_at, user_id is the caller's. A row is written only through
-- the columns the caller holds a grant on, so profiles' server-owned columns
-- and reminders' delivery columns are never taken from the phone, and a key
-- the row leaves out keeps the server's value (or the default, for a new row).
create function public.sync_push(changes jsonb)
returns jsonb
language plpgsql
volatile
security invoker
set search_path = ''
set timezone = 'UTC'
as $$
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
$$;

-- ---------------------------------------------------------------------------
-- The nightly purge (docs/BACKEND_SCHEMA.md, "Retention and purge")
-- ---------------------------------------------------------------------------

-- Writes the tombstone of a row purge_deleted() removes (synced_triggers.sql
-- fires it only while rewizyta.purging is on). Invoker: tombstones has RLS
-- forced and a select policy only, so only a role that bypasses RLS, postgres
-- running the purge, gets a row in. An id already there (another account's
-- reused id) keeps its first tombstone rather than fail the night.
create function public.tombstone_purged_row()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  insert into public.tombstones (id, user_id, entity)
  values (old.id, old.user_id, tg_table_name)
  on conflict (id) do nothing;
  return null;
end;
$$;

-- Hard-deletes, with a tombstone each (while rewizyta.purging is on):
--   * soft-deleted rows in every synced table but profiles, 30 days after the
--     server received the deletion, and every row their foreign keys cascade to.
--     The 30 days run from the row's last server_updated_at;
--   * reminders whose send time is more than 12 months past;
-- and deletes Supabase Auth's audit entries older than 30 days.
-- One statement per table: each sees the cascades of the ones before, so a
-- service type is purged only once no equipment, purged or not, points at it
-- (that key has no action and would fail the whole run at commit). Rows with an
-- optional link go before the rows they link to, because clearing the link
-- would stamp them again. The audit
-- delete is last; the job is all or nothing, and a failed night is retried by
-- the next. The flag is switched off again at the end, so a delete later in
-- the same transaction (delete_account) leaves no tombstone. Run nightly by
-- pg_cron as postgres (synced_cron.sql), which bypasses RLS.
create function public.purge_deleted()
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  select pg_catalog.set_config('rewizyta.purging', 'on', true);
  delete from public.clients where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.visits where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.visit_items where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.reminders
  where (deleted_at is not null and server_updated_at < now() - interval '30 days')
    or send_at < now() - interval '12 months';
  delete from public.equipment where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.appointments where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.devices where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from public.service_types s
  where s.deleted_at is not null and s.server_updated_at < now() - interval '30 days'
    and not exists (
      select 1 from public.equipment e where e.user_id = s.user_id and e.service_type_id = s.id
    );
  delete from public.trades where deleted_at is not null and server_updated_at < now() - interval '30 days';
  delete from auth.audit_log_entries where created_at < now() - interval '30 days';
  select pg_catalog.set_config('rewizyta.purging', 'off', true);
$$;

-- ---------------------------------------------------------------------------
-- Starting the reminder functions from cron (docs/TRD.md, "SMS on the server";
-- synced_cron.sql). The address and the secret are Vault entries the owner adds
-- (README.md, "Reminder jobs"); without them the jobs stay idle. Cron only.
-- ---------------------------------------------------------------------------

-- Queues a POST to one reminder function. Returns pg_net's request id, or null
-- when this project has no address or no secret. pg_net's own errors quote the
-- address (or the whole row, secret included), and cron stores them, so they are
-- replaced by a fixed one.
create function public.call_reminder_job(p_function text)
returns bigint
language plpgsql
volatile
strict
security invoker
set search_path = ''
as $$
begin
  return (
    select net.http_post(
      url := u.decrypted_secret || '/' || p_function,
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || s.decrypted_secret
      ),
      body := '{}'::jsonb,
      -- A sending run takes 100 seconds plus one SMS; Supabase ends it at 150.
      timeout_milliseconds := 150000
    )
    from vault.decrypted_secrets u
    cross join vault.decrypted_secrets s
    where u.name = 'reminder_jobs_url' and u.decrypted_secret is not null
      and s.name = 'reminder_jobs_secret' and s.decrypted_secret is not null
  );
exception when others then
  raise exception 'reminder jobs: the request for % was refused, check the Vault entry reminder_jobs_url', p_function;
end;
$$;

-- Raises when the last night or the current sending does not look healthy.
-- net.http_post only queues, so only the answers tell (pg_net keeps them 6
-- hours). The messages are fixed text: nothing from Vault or from an answer.
create function public.check_reminder_jobs()
returns void
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_entries integer;
  v_due jsonb;
  v_sending jsonb;
  v_problems text;
begin
  select count(*) into v_entries from vault.secrets
  where name in ('reminder_jobs_url', 'reminder_jobs_secret');
  if v_entries = 0 then
    return;
  elsif v_entries = 1 then
    raise exception 'reminder jobs: only one of the Vault entries reminder_jobs_url and reminder_jobs_secret exists';
  end if;

  -- CASE, so nothing that is not JSON is ever cast.
  select a.body into v_due
  from (
    select r.id, r.created,
      case when r.status_code = 200 and pg_catalog.pg_input_is_valid(r.content, 'jsonb')
        then r.content::jsonb end as body
    from net._http_response r
    where r.created > now() - interval '5 hours'
  ) a
  where jsonb_typeof(a.body) = 'object' and a.body ? 'created'
  order by a.created desc, a.id desc
  limit 1;

  select a.body into v_sending
  from (
    select r.id, r.created,
      case when r.status_code = 200 and pg_catalog.pg_input_is_valid(r.content, 'jsonb')
        then r.content::jsonb end as body
    from net._http_response r
    where r.created > now() - interval '15 minutes'
  ) a
  where jsonb_typeof(a.body) = 'object' and a.body ? 'sent'
  order by a.created desc, a.id desc
  limit 1;

  -- Healthy only on an exact 0 and false: a missing or null value is a fault.
  v_problems := concat_ws('; ',
    case
      when v_due is null then 'send-due-reminders: no answer in the last 5 hours'
      when v_due -> 'failed' is distinct from '0'::jsonb then 'send-due-reminders: accounts failed'
    end,
    case
      when v_sending is null then 'send-pending-sms: no answer in the last 15 minutes'
      when v_sending -> 'stopped' is distinct from 'false'::jsonb then 'send-pending-sms: the run stopped early'
    end
  );
  if v_problems <> '' then
    raise exception '%', v_problems;
  end if;
end;
$$;

-- The result of the newest check-reminder-jobs run, read by
-- check-reminder-night.yml after the check has run. anon may call it, so that
-- workflow needs no secret of its own: every answer is fixed text (only what
-- check_reminder_jobs() raises is passed on), and the public log of the
-- workflow shows the same. Security definer to read Vault's names and
-- pg_cron's history.
create function public.reminder_jobs_status()
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_message text;
begin
  if not exists (
    select from vault.secrets where name in ('reminder_jobs_url', 'reminder_jobs_secret')
  ) then
    return 'not set up';
  end if;

  select d.status, d.return_message into v_status, v_message
  from cron.job_run_details d
  join cron.job j on j.jobid = d.jobid
  where j.jobname = 'check-reminder-jobs' and d.start_time > now() - interval '24 hours'
  order by d.start_time desc, d.runid desc
  limit 1;

  if not found then
    return 'check-reminder-jobs: did not run';
  elsif v_status = 'succeeded' then
    return 'ok';
  elsif v_status = 'failed' then
    -- Anchored at the start and cut at the line break, so no other error and no
    -- context line gets through.
    return coalesce(
      substring(v_message from '^ERROR: +((?:send-due-reminders|send-pending-sms|reminder jobs): [^\n\r]*)'),
      'check-reminder-jobs: failed');
  end if;
  return 'check-reminder-jobs: not finished';
end;
$$;

-- ---------------------------------------------------------------------------
-- The daily reminder job (docs/TRD.md, "SMS on the server"), run by the
-- send-due-reminders function as the service role. It bypasses RLS, so every
-- read and write below names the account. They return one value, not a set of
-- rows, because the API cuts a set at max_rows.
-- ---------------------------------------------------------------------------

-- Accounts the daily job visits: reminders on, business name and phone present.
-- Reads no offsets or key, so one broken profile cannot fail the
-- list. A phone that decrypts to blank is left to due_reminders_to_create.
create function public.due_reminder_accounts()
returns uuid[]
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(array_agg(p.user_id order by p.user_id), '{}')
  from public.profiles p
  where p.reminders_enabled and p.business_name ~ '\S' and p.phone is not null;
$$;

-- What is still to create for one account on the Warsaw day of p_now, decrypted:
-- one object per client, due date and offset. Every account works in Polish
-- time; profiles.timezone is not read. Names are cut to 200 characters and the
-- template to 1,000 (the app's Profile.maxTemplateLength).
create function public.due_reminders_to_create(p_user_id uuid, p_now timestamptz)
returns jsonb
language sql
stable
security invoker
set search_path = ''
as $$
  with account as (
    select p.user_id, left(p.business_name, 200) as business_name,
      public.pii_decrypt_for(p.user_id, p.phone) as business_phone,
      left(p.sms_template, 1000) as sms_template, p.reminder_offsets_days,
      (p_now at time zone 'Europe/Warsaw')::date as today
    from public.profiles p
    where p.user_id = p_user_id and p.reminders_enabled and p.business_name ~ '\S'
  ),
  due as (
    select e.client_id, e.next_due_at as due_on, e.next_due_at - a.today as offset_days,
      -- 08:00 of the day; the booking cut-off is its midnight.
      (a.today + time '08:00') at time zone 'Europe/Warsaw' as send_at,
      a.today::timestamp at time zone 'Europe/Warsaw' as day_start,
      case when count(*) = 1 then (array_agg(e.id))[1] end as equipment_id,
      jsonb_agg(jsonb_build_object('name', left(s.name, 200), 'template_key', s.template_key)
        order by s.sort_order, s.id) as services
    from account a
    join public.equipment e on e.user_id = a.user_id and e.deleted_at is null
      and e.next_due_at - a.today = any (a.reminder_offsets_days)
    join public.service_types s on s.user_id = e.user_id and s.id = e.service_type_id
    group by e.client_id, e.next_due_at, a.today
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'client_id', d.client_id,
      'due_on', d.due_on,
      'offset_days', d.offset_days,
      'send_at', d.send_at,
      'equipment_id', d.equipment_id,
      'template', a.sms_template,
      'client_name', left(public.pii_decrypt_for(p_user_id, c.name), 200),
      'client_phone', public.pii_decrypt_for(p_user_id, c.phone),
      'business_name', a.business_name,
      'business_phone', a.business_phone,
      'services', d.services
    ) order by d.client_id, d.due_on), '[]')
  from due d
  cross join account a
  join public.clients c on c.user_id = p_user_id and c.id = d.client_id and c.deleted_at is null
  where a.business_phone ~ '\S'
    and public.pii_decrypt_for(p_user_id, c.phone) ~ '\S'
    -- An open booking, as the app counts one (AppointmentsService).
    and not exists (
      select 1 from public.appointments b
      where b.user_id = p_user_id and b.client_id = d.client_id and b.status = 'planned'
        and b.deleted_at is null and b.starts_at >= d.day_start
    )
    -- Cancelled and soft-deleted reminders still hold their place.
    and not exists (
      select 1 from public.reminders r
      where r.user_id = p_user_id and r.client_id = d.client_id and r.kind = 'due'
        and r.due_on = d.due_on and r.offset_days = d.offset_days
    );
$$;

-- Encrypts and inserts; a reminder that exists is skipped (reminders_due_idx),
-- and so is one whose client or equipment is not p_user_id's. The number is cut
-- to 50 characters and the text to 4,000, both past what can be sent, so the row
-- stays under the 20 kB the phone may write and the phone can still cancel it.
-- Returns how many were inserted.
create function public.create_due_reminders(p_user_id uuid, p_reminders jsonb)
returns integer
language sql
volatile
security invoker
set search_path = ''
as $$
  with inserted as (
    insert into public.reminders (id, user_id, client_id, kind, equipment_id, due_on, offset_days,
      send_at, phone, body, status)
    select gen_random_uuid(), p_user_id, n.client_id, 'due', n.equipment_id, n.due_on, n.offset_days,
      n.send_at, public.pii_encrypt_for(p_user_id, left(n.phone, 50)),
      public.pii_encrypt_for(p_user_id, left(n.body, 4000)),
      'pending'
    from jsonb_to_recordset(p_reminders) as n(client_id uuid, due_on date, offset_days integer,
      send_at timestamptz, equipment_id uuid, phone text, body text)
    -- A null in the guard's columns would not collide.
    where n.due_on is not null and n.offset_days is not null
      and exists (select 1 from public.clients c where c.user_id = p_user_id and c.id = n.client_id)
      and (n.equipment_id is null or exists (
        select 1 from public.equipment e
        where e.user_id = p_user_id and e.id = n.equipment_id and e.client_id = n.client_id
      ))
    on conflict (client_id, due_on, offset_days) where kind = 'due' do nothing
    returning 1
  )
  select count(*)::integer from inserted;
$$;

-- ---------------------------------------------------------------------------
-- Sending (docs/TRD.md, "SMS on the server"), run by the send-pending-sms
-- function as the service role. Only kind = 'due' for now. Every status change
-- gives a later updated_at, because the phone applies a pulled row only when it
-- is strictly newer. A reminder goes out in the 12 hours after send_at.
-- ---------------------------------------------------------------------------

-- The least() in each bump: the phone can push any updated_at on its pending
-- reminder, and adding to the largest timestamp raises, which would fail the run
-- for every account.

-- Cancels what no longer applies, then fails what is more than 12 hours late.
create function public.settle_due_sms()
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  update public.reminders r
  set status = 'cancelled', updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.kind = 'due' and r.status = 'pending'
    and (
      exists (
        select 1 from public.clients c
        where c.user_id = r.user_id and c.id = r.client_id and c.deleted_at is not null
      )
      or exists (
        select 1 from public.profiles p where p.user_id = r.user_id and not p.reminders_enabled
      )
      -- An open booking, as due_reminders_to_create counts one. send_at is
      -- 08:00 in Warsaw, so 8 hours earlier is midnight of the reminder's day (an
      -- hour off on the two days the clocks change).
      or exists (
        select 1 from public.appointments b
        where b.user_id = r.user_id and b.client_id = r.client_id and b.status = 'planned'
          and b.deleted_at is null and b.starts_at >= r.send_at - interval '8 hours'
      )
      or not exists (
        select 1 from public.equipment e
        where e.user_id = r.user_id and e.client_id = r.client_id and e.deleted_at is null
          and e.next_due_at = r.due_on
      )
    );

  update public.reminders r
  set status = 'failed', error = 'expired',
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.kind = 'due' and r.status = 'pending' and r.send_at <= now() - interval '12 hours';
$$;

-- Takes one reminder, marks it sent and returns it decrypted; no row when none
-- is left. The oldest updated_at goes first, so a released one goes to the back.
--
-- p_billing false: no period, no limit. The default keeps a caller without the
-- argument limited, and so does a null. With billing, a reminder is taken only
-- when paid_until is not before its own day (due_on - offset_days) and the
-- account has sent fewer than 300 messages, of any kind and length, in this
-- month and fewer than 50 today. One that is not taken stays pending, for a new
-- date or for settle_due_sms to expire. The counts take no lock, so two
-- overlapping runs may each take the last free message.
create function public.claim_due_sms(p_billing boolean default true)
returns table (id uuid, user_id uuid, phone text, body text, sender text)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
declare
  v_billing boolean := p_billing is not false;
  v_row record;
  v_phone text;
  v_body text;
  v_error text;
begin
  loop
    -- Client and switch again: settle runs once, claims go on long after it.
    -- Only the reminder is locked, never the profile or the client.
    select r.id, r.user_id, r.phone, r.body, p.sms_sender_name
    into v_row
    from public.reminders r
    join public.clients c on c.user_id = r.user_id and c.id = r.client_id
    join public.profiles p on p.user_id = r.user_id
    where r.kind = 'due' and r.status = 'pending' and r.deleted_at is null
      and r.send_at <= now() and r.send_at > now() - interval '12 hours'
      and c.deleted_at is null and p.reminders_enabled
      -- A null paid_until fails the comparison. The month and the day are
      -- Warsaw's for every account.
      and (not v_billing or (
        p.paid_until >= r.due_on - r.offset_days
        and (
          select count(*) from public.reminders s
          where s.user_id = r.user_id
            and s.sent_at >= date_trunc('month', now(), 'Europe/Warsaw')
        ) < 300
        and (
          select count(*) from public.reminders s
          where s.user_id = r.user_id
            and s.sent_at >= date_trunc('day', now(), 'Europe/Warsaw')
        ) < 50
      ))
    order by r.updated_at, r.id
    limit 1
    for update of r skip locked;

    if not found then
      return;
    end if;

    v_error := null;
    -- Only what a broken row raises (wrong key or corrupt data, no key, bytes
    -- that are not UTF-8). Anything else is the system's fault and must fail the
    -- call, not mark every row in turn.
    begin
      v_phone := public.pii_decrypt_for(v_row.user_id, v_row.phone);
      v_body := public.pii_decrypt_for(v_row.user_id, v_row.body);
    exception
      when external_routine_invocation_exception or invalid_authorization_specification
        or character_not_in_repertoire then
        v_error := 'unreadable';
    end;

    -- Polish numbers only, and at most three SMS: 459 places of plain ASCII,
    -- where ^ { } [ ] \ ~ | take two each, or 201 characters once one is outside
    -- it (more bytes than characters), as the app counts them (sms_length.dart).
    if v_error is null and v_billing then
      if v_phone !~ '^\+48[0-9]{9}$' then
        v_error := 'unsupported_number';
      -- In parentheses: PL/pgSQL ends a condition at the first bare `then`.
      elsif (case when octet_length(v_body) > char_length(v_body)
          then char_length(v_body) > 201
          -- Everything twice, less the characters that take one place.
          else 2 * char_length(v_body) - char_length(translate(v_body, '^{}[]\~|', '')) > 459
        end) then
        v_error := 'too_long';
      end if;
    end if;

    if v_error is null then
      return query
        update public.reminders r
        set status = 'sent', sent_at = now(),
          updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
        where r.id = v_row.id
        returning r.id, r.user_id, v_phone, v_body, v_row.sms_sender_name;
      return;
    end if;

    update public.reminders r
    set status = 'failed', error = v_error,
      updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
    where r.id = v_row.id;
  end loop;
end;
$$;

-- p_error null: stores the gateway's id, keeping one a delivery report set
-- first. Otherwise: failed with that error, sent_at null.
create function public.finish_due_sms(p_id uuid, p_provider_message_id text, p_error text)
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  update public.reminders r
  set provider_message_id = p_provider_message_id,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and p_error is null and r.provider_message_id is null;

  update public.reminders r
  set status = 'failed', error = p_error, sent_at = null,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and p_error is not null and r.kind = 'due' and r.status = 'sent'
    and r.provider_message_id is null;
$$;

-- Back to pending, sent_at null. A late call cannot bring back a delivered row.
create function public.release_due_sms(p_id uuid)
returns void
language sql
volatile
security invoker
set search_path = ''
as $$
  update public.reminders r
  set status = 'pending', sent_at = null,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and r.kind = 'due' and r.status = 'sent' and r.provider_message_id is null;
$$;

-- One delivery report, from the sms-webhook function. p_error null: delivered,
-- also over pending, failed or cancelled, because the SMS did arrive. Otherwise:
-- failed, only from sent or pending, and sent_at stays because the message was
-- sent. Both fill the gateway's id and sent_at only when null. True when the row
-- changed.
create function public.record_sms_delivery(p_id uuid, p_provider_message_id text, p_error text)
returns boolean
language sql
volatile
security invoker
set search_path = ''
as $$
  with changed as (
    update public.reminders r
    set status = case when p_error is null then 'delivered' else 'failed' end,
      error = p_error,
      provider_message_id = coalesce(r.provider_message_id, p_provider_message_id),
      sent_at = coalesce(r.sent_at, now()),
      updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
    where r.id = p_id
      and case when p_error is null then r.status <> 'delivered' else r.status in ('sent', 'pending') end
    returning 1
  )
  select exists (select 1 from changed);
$$;
