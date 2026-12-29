SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.waitlist_claim_launch_mail()
  RETURNS TABLE (
    id                uuid,
    email             text,
    promo_code        text,
    unsubscribe_token text
  )
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  update public.waitlist_signups as s
  set last_mailed_at = now()
  -- A scalar subquery, not "in": no plan can update more than one row.
  where s.id = (
    select w.id
    from public.waitlist_signups as w
    where w.confirmed_at is not null and w.unsubscribed_at is null and w.last_mailed_at is null
    order by w.created_at, w.id
    limit 1
    for update skip locked
  )
  returning s.id, s.email, s.promo_code, s.unsubscribe_token;
$function$;

REVOKE ALL ON FUNCTION "public"."waitlist_claim_launch_mail"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.waitlist_release_launch_mail (
  p_id uuid
)
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  update public.waitlist_signups as s
  set last_mailed_at = null
  where s.id = p_id;
$function$;

REVOKE ALL ON FUNCTION "public"."waitlist_release_launch_mail"(uuid) FROM PUBLIC, "anon", "authenticated";

GRANT EXECUTE ON FUNCTION "public"."waitlist_claim_launch_mail"() TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."waitlist_release_launch_mail"(uuid) TO "postgres", "service_role";
