SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.reminder_jobs_status()
  RETURNS text
  LANGUAGE plpgsql
  STABLE
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."reminder_jobs_status"() FROM PUBLIC, "authenticated", "service_role";

GRANT EXECUTE ON FUNCTION "public"."reminder_jobs_status"() TO "anon", "postgres";
