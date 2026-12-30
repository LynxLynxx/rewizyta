SET local check_function_bodies = off;

CREATE EXTENSION IF NOT EXISTS "pg_net" SCHEMA "extensions";

CREATE OR REPLACE FUNCTION public.call_reminder_job (
  p_function text
)
  RETURNS bigint
  LANGUAGE plpgsql
  STRICT
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."call_reminder_job"(text) FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.check_reminder_jobs()
  RETURNS void
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."check_reminder_jobs"() FROM PUBLIC, "anon", "authenticated", "service_role";

GRANT EXECUTE ON FUNCTION "public"."call_reminder_job"(text) TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."check_reminder_jobs"() TO "postgres";

SELECT cron.schedule_in_database('check-reminder-jobs', '30 8 * * *', 'select public.check_reminder_jobs()', 'postgres', NULL, true);

SELECT cron.schedule_in_database('cron-history-purge', '40 3 * * *', 'delete from cron.job_run_details where end_time < now() - interval ''30 days''', 'postgres', NULL, true);

SELECT cron.schedule_in_database('send-due-reminders', '10 1,4 * * *', 'select public.call_reminder_job(''send-due-reminders'')', 'postgres', NULL, true);

SELECT cron.schedule_in_database('send-pending-sms', '*/5 * * * *', 'select public.call_reminder_job(''send-pending-sms'')', 'postgres', NULL, true);
