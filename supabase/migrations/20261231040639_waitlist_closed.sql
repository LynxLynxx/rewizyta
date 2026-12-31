SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.waitlist_signup (
  p_email   text,
  p_trade   text    DEFAULT NULL::text,
  p_source  text    DEFAULT NULL::text,
  p_answers jsonb   DEFAULT NULL::jsonb,
  p_phone   text    DEFAULT NULL::text,
  p_consent boolean DEFAULT false
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
declare
  v_email constant text := lower(trim(p_email));
  v_consented_at constant timestamptz := case when p_consent then now() end;
  v_opted_out boolean;
  v_row public.waitlist_signups;
  v_status text;
  v_mail text;
begin
  -- Today is the date in Europe/Warsaw, as in waitlist_purge().
  if exists (
    select 1 from public.waitlist_launch
    where (now() at time zone 'Europe/Warsaw')::date >= launched_on
  ) then
    return jsonb_build_object(
      'status', 'closed',
      'mail', null,
      'promo_code', null,
      'confirm_token', null,
      'unsubscribe_token', null
    );
  end if;

  v_opted_out := exists (
    select 1 from public.waitlist_opt_outs where email_hash = public.waitlist_email_hash(v_email)
  );

  for attempt in 1..5 loop
    begin
      insert into public.waitlist_signups (
        email, trade, source, answers, phone, consented_at,
        confirm_token, signup_mailed_at, unsubscribe_token, promo_code, unsubscribed_at
      )
      values (
        v_email, p_trade, p_source, p_answers, case when p_consent then p_phone end, v_consented_at,
        public.waitlist_random_token(), now(), public.waitlist_random_token(), public.waitlist_promo_code(),
        case when v_opted_out then now() end
      )
      on conflict (email) do nothing
      returning * into v_row;
      exit;
    exception when unique_violation then
      -- The e-mail conflict is handled above, so this is a promo code
      -- collision (about 1 in 10^11 per row). Draw again.
      if attempt = 5 then
        raise;
      end if;
    end;
  end loop;

  if v_row.id is not null then
    return jsonb_build_object(
      'status', case when v_opted_out then 'resubscribed' else 'created' end,
      'mail', 'confirm',
      'promo_code', v_row.promo_code,
      'confirm_token', v_row.confirm_token,
      'unsubscribe_token', v_row.unsubscribe_token
    );
  end if;

  select * into strict v_row from public.waitlist_signups where email = v_email for update;

  if v_row.unsubscribed_at is not null then
    v_status := 'resubscribed';
  elsif v_row.confirmed_at is not null then
    v_status := 'confirmed';
  else
    v_status := 'pending';
  end if;

  if v_row.signup_mailed_at is null or v_row.signup_mailed_at <= now() - interval '15 minutes' then
    v_mail := case when v_status = 'confirmed' then 'code' else 'confirm' end;
  end if;

  update public.waitlist_signups
  set
    confirm_token = case
      when v_mail = 'confirm' then coalesce(confirm_token, public.waitlist_random_token())
      else confirm_token
    end,
    signup_mailed_at = case when v_mail is not null then now() else signup_mailed_at end
  where id = v_row.id
  returning * into v_row;

  return jsonb_build_object(
    'status', v_status,
    'mail', v_mail,
    'promo_code', v_row.promo_code,
    'confirm_token', case when v_mail = 'confirm' then v_row.confirm_token end,
    'unsubscribe_token', v_row.unsubscribe_token
  );
end;
$function$;
