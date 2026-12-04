SET local check_function_bodies = off;

ALTER TABLE "public"."account_deletions"
  DROP CONSTRAINT "account_deletions_reason_check";

DROP FUNCTION "public"."delete_account_by_email"(text, timestamp WITH time zone, text);

CREATE OR REPLACE FUNCTION public.delete_account_by_email (
  p_email        text,
  p_requested_at timestamp with time zone,
  p_reason       text                     DEFAULT 'email_request'::text
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_user_id uuid;
begin
  select id into v_user_id
  from auth.users
  where lower(email) = lower(btrim(p_email));

  if v_user_id is null then
    raise exception 'delete_account_by_email: no account has this address' using errcode = 'P0002';
  end if;

  perform public.delete_account(v_user_id, p_reason, p_requested_at);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."delete_account_by_email"(text, timestamp WITH time zone, text) FROM PUBLIC, "anon", "authenticated";

-- Hand-written: rows from before the codes. The operator's old default becomes
-- its code; any other text is dropped, because free text could carry personal
-- data and this table is kept for good.
UPDATE "public"."account_deletions"
SET reason = CASE WHEN reason = 'e-mail request' THEN 'email_request' END
WHERE reason NOT IN ('no_longer_needed', 'missing_feature', 'too_expensive', 'switched_app', 'other', 'email_request');

ALTER TABLE "public"."account_deletions"
  ADD CONSTRAINT "account_deletions_reason_check"
    CHECK ((reason = ANY (ARRAY['no_longer_needed'::text, 'missing_feature'::text, 'too_expensive'::text, 'switched_app'::text, 'other'::text, 'email_request'::text])));

GRANT EXECUTE ON FUNCTION "public"."delete_account_by_email"(text, timestamp WITH time zone, text) TO "postgres", "service_role";
