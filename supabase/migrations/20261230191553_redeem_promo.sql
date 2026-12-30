SET local check_function_bodies = off;

CREATE TABLE "public"."promo_redemptions" (
  "user_id"     uuid                     NOT NULL,
  "redeemed_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "promo_redemptions_pkey" PRIMARY KEY (user_id)
);

ALTER TABLE "public"."promo_redemptions"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."promo_redemptions"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."promo_redemptions" FROM "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.redeem_promo (
  p_user_id uuid,
  p_code    text
)
  RETURNS jsonb
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
declare
  v_paid_until date;
  v_code public.waitlist_signups;
begin
  if not public.rate_limit_hit('redeem_promo:' || p_user_id, 10, interval '1 hour') then
    return jsonb_build_object('status', 'rate_limited', 'paid_until', null);
  end if;

  -- Raises P0002 when there is no profile.
  select paid_until into strict v_paid_until
  from public.profiles where user_id = p_user_id for update;

  select * into v_code from public.waitlist_signups where promo_code = p_code for update;

  if not found then
    return jsonb_build_object('status', 'unknown_code', 'paid_until', null);
  end if;
  -- A repeat after a lost answer: same result, nothing written.
  if v_code.redeemed_by = p_user_id then
    return jsonb_build_object('status', 'redeemed', 'paid_until', v_paid_until);
  end if;
  -- redeemed_by is null once that account is deleted; the code stays used.
  if v_code.redeemed_at is not null then
    return jsonb_build_object('status', 'code_used', 'paid_until', null);
  end if;
  -- The primary key refuses a second code. A later raise takes the row back.
  insert into public.promo_redemptions (user_id) values (p_user_id) on conflict (user_id) do nothing;
  if not found then
    return jsonb_build_object('status', 'account_redeemed', 'paid_until', null);
  end if;
  if v_code.promo_reward is distinct from 'trial_90d' then
    raise exception 'redeem_promo: unsupported reward' using errcode = '0A000';
  end if;

  update public.waitlist_signups
  set redeemed_at = now(), redeemed_by = p_user_id
  where id = v_code.id;

  -- updated_at moves one step past the row's own value, not to now(): the
  -- phone takes a pulled row only when it is newer than its own, and an edit
  -- still waiting there (the business name typed a minute ago) must stay the
  -- newer one, or it is lost. least() keeps an absurd client value in range.
  -- Today is the date in Europe/Warsaw for every account.
  update public.profiles
  set
    paid_until = greatest(paid_until, (now() at time zone 'Europe/Warsaw')::date + 90),
    updated_at = least(updated_at, timestamptz '9999-12-31+00') + interval '1 microsecond'
  where user_id = p_user_id
  returning paid_until into v_paid_until;

  return jsonb_build_object('status', 'redeemed', 'paid_until', v_paid_until);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."redeem_promo"(uuid, text) FROM PUBLIC, "anon", "authenticated";

ALTER TABLE "public"."promo_redemptions"
  ADD CONSTRAINT "promo_redemptions_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

COMMENT ON TABLE "public"."promo_redemptions" IS 'One row per account that used a promo code. Service role only (RLS forced, no policy).';

COMMENT ON TABLE "public"."rate_limits" IS 'Hit counters keyed by a keyed hash of the caller, or its account id. Rows older than a day are deleted on the next hit.';

GRANT EXECUTE ON FUNCTION "public"."redeem_promo"(uuid, text) TO "postgres", "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."promo_redemptions" TO "postgres", "service_role";
