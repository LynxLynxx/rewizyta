SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.claim_due_sms()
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
  v_row record;
  v_phone text;
  v_body text;
  v_readable boolean;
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
    order by r.updated_at, r.id
    limit 1
    for update of r skip locked;

    if not found then
      return;
    end if;

    -- Only what a broken row raises (wrong key or corrupt data, no key, bytes
    -- that are not UTF-8). Anything else is the system's fault and must fail the
    -- call, not mark every row in turn.
    begin
      v_phone := public.pii_decrypt_for(v_row.user_id, v_row.phone);
      v_body := public.pii_decrypt_for(v_row.user_id, v_row.body);
      v_readable := true;
    exception
      when external_routine_invocation_exception or invalid_authorization_specification
        or character_not_in_repertoire then
        v_readable := false;
    end;

    if v_readable then
      return query
        update public.reminders r
        set status = 'sent', sent_at = now(),
          updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
        where r.id = v_row.id
        returning r.id, r.user_id, v_phone, v_body, v_row.sms_sender_name;
      return;
    end if;

    update public.reminders r
    set status = 'failed', error = 'unreadable',
      updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
    where r.id = v_row.id;
  end loop;
end;
$function$;

REVOKE ALL ON FUNCTION "public"."claim_due_sms"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.finish_due_sms (
  p_id                  uuid,
  p_provider_message_id text,
  p_error               text
)
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  update public.reminders r
  set provider_message_id = p_provider_message_id,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and p_error is null and r.provider_message_id is null;

  update public.reminders r
  set status = 'failed', error = p_error, sent_at = null,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and p_error is not null and r.kind = 'due' and r.status = 'sent'
    and r.provider_message_id is null;
$function$;

REVOKE ALL ON FUNCTION "public"."finish_due_sms"(uuid, text, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.release_due_sms (
  p_id uuid
)
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  update public.reminders r
  set status = 'pending', sent_at = null,
    updated_at = greatest(now(), least(r.updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond')
  where r.id = p_id and r.kind = 'due' and r.status = 'sent' and r.provider_message_id is null;
$function$;

REVOKE ALL ON FUNCTION "public"."release_due_sms"(uuid) FROM PUBLIC, "anon", "authenticated";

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
      -- 08:00 local, so 8 hours earlier is local midnight of the reminder's day
      -- (an hour off on the two DST days). Not `at time zone`: a bad
      -- profiles.timezone, which the phone writes, raises and would stop the
      -- whole queue.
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

REVOKE ALL ON FUNCTION "public"."settle_due_sms"() FROM PUBLIC, "anon", "authenticated";

CREATE INDEX reminders_due_pending_idx ON public.reminders USING btree (updated_at, id)
  WHERE ((kind = 'due'::text) AND (status = 'pending'::text));

GRANT EXECUTE ON FUNCTION "public"."claim_due_sms"() TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."finish_due_sms"(uuid, text, text) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."release_due_sms"(uuid) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."settle_due_sms"() TO "postgres", "service_role";
