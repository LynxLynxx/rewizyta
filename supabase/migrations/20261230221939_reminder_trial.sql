SET local check_function_bodies = off;

DROP FUNCTION "public"."claim_due_sms"();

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
      -- A null paid_until fails the comparison. The month is Warsaw's for
      -- every account: profiles.timezone is the phone's to write.
      and (not v_billing or (
        p.paid_until >= r.due_on - r.offset_days
        and (
          select count(*) from public.reminders s
          where s.user_id = r.user_id
            and s.sent_at >= date_trunc('month', now(), 'Europe/Warsaw')
        ) < 300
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

    -- Polish numbers only, and at most three SMS: 459 characters of plain
    -- ASCII, or 201 once one character is outside it (more bytes than
    -- characters), as the app counts them (sms_length.dart). Characters that
    -- take two places in an SMS count once here, so a text full of them can go
    -- out as more than three.
    if v_error is null and v_billing then
      if v_phone !~ '^\+48[0-9]{9}$' then
        v_error := 'unsupported_number';
      -- In parentheses: PL/pgSQL ends a condition at the first bare `then`.
      elsif char_length(v_body)
        > (case when octet_length(v_body) > char_length(v_body) then 201 else 459 end) then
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

REVOKE ALL ON FUNCTION "public"."claim_due_sms"(boolean) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.handle_new_user()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
begin
  perform vault.create_secret(
    encode(extensions.gen_random_bytes(32), 'base64'),
    'pii_key:' || new.id
  );
  insert into public.profiles (user_id, paid_until)
  values (new.id, (now() at time zone 'Europe/Warsaw')::date + 30);
  return new;
end;
$function$;

CREATE INDEX reminders_user_id_sent_at_idx ON public.reminders USING btree (user_id, sent_at)
  WHERE (sent_at IS NOT NULL);

GRANT EXECUTE ON FUNCTION "public"."claim_due_sms"(boolean) TO "postgres", "service_role";


-- Hand-written (#111): existing profiles without a date get the same 30-day trial as new ones; a date
-- already set is never touched. updated_at moves one step past the row's own value, not to now(), as in
-- redeem_promo: an edit still waiting on the phone must stay the newer one, or it is lost. least() keeps
-- an absurd client value in range.
update public.profiles
set
  paid_until = (now() at time zone 'Europe/Warsaw')::date + 30,
  updated_at = least(updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond'
where paid_until is null;
