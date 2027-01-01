SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.claim_due_sms (
  p_billing boolean DEFAULT true
)
  RETURNS TABLE (
    id      uuid,
    user_id uuid,
    phone   text,
    body    text,
    sender  text
  )
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.create_due_reminders (
  p_user_id   uuid,
  p_reminders jsonb
)
  RETURNS integer
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.delete_account (
  p_user_id      uuid,
  p_reason       text                     DEFAULT NULL::text,
  p_requested_at timestamp with time zone DEFAULT now()
)
  RETURNS text
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_email text;
  v_deleted_email text;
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
  -- The returned address comes from this delete and not from the read above:
  -- of two calls at the same time, only the one that deleted the row gets it.
  delete from auth.users where id = p_user_id returning email into v_deleted_email;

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

  -- No foreign key ties these to the user. After the auth.users delete for the
  -- same reason as the audit log.
  -- linking_target_id is read through jsonb: not every version of Auth has it.
  delete from auth.flow_state f
  where f.user_id = p_user_id or to_jsonb(f) ->> 'linking_target_id' = p_user_id::text;

  insert into public.account_deletions (user_id_hash, requested_at, completed_at, reason)
  values (
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_user_id::text, 'UTF8')), 'hex'),
    p_requested_at,
    pg_catalog.clock_timestamp(),
    p_reason
  )
  on conflict (user_id_hash) do nothing;

  return nullif(v_deleted_email, '');
end;
$function$;

CREATE OR REPLACE FUNCTION public.due_reminders_to_create (
  p_user_id uuid,
  p_now     timestamp with time zone
)
  RETURNS jsonb
  LANGUAGE sql
  STABLE
  SET search_path TO ''
  AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.purge_deleted()
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.set_server_updated_at()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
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
$function$;

CREATE OR REPLACE FUNCTION public.settle_due_sms()
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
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
$function$;

-- Hand-written: a row outside the checks below takes the column's default (null
-- for next_due_at), with a later updated_at so the phone pulls it. Every other
-- row keeps its stamps.
update public.equipment
set next_due_at = null,
  updated_at = greatest(now(), least(updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
where not isfinite(next_due_at);

update public.profiles
set reminder_offsets_days = default,
  updated_at = greatest(now(), least(updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
where not (
  cardinality(reminder_offsets_days) <= 5
  and 0 <= all (reminder_offsets_days) and 365 >= all (reminder_offsets_days)
) or array_ndims(reminder_offsets_days) > 1 or array_to_string(reminder_offsets_days, ',', '*') like '%*%';

ALTER TABLE "public"."equipment"
  ADD CONSTRAINT "equipment_next_due_at_check" CHECK (isfinite(next_due_at));

ALTER TABLE "public"."profiles"
  ADD CONSTRAINT "profiles_reminder_offsets_days_check"
    CHECK
    (((cardinality(reminder_offsets_days) <= 5) AND (0 <= ALL (reminder_offsets_days)) AND (365 >= ALL (reminder_offsets_days)) AND (array_position(reminder_offsets_days,
    NULL::integer) IS NULL)));
