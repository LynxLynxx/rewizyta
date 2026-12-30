SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.record_sms_delivery (
  p_id                  uuid,
  p_provider_message_id text,
  p_error               text
)
  RETURNS boolean
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."record_sms_delivery"(uuid, text, text) FROM PUBLIC, "anon", "authenticated";

GRANT EXECUTE ON FUNCTION "public"."record_sms_delivery"(uuid, text, text) TO "postgres", "service_role";
