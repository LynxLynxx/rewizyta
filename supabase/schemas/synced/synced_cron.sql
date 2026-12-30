-- The nightly purge, 03:00 UTC (after the 02:30 waitlist purge). Runs as the
-- role that schedules it (postgres in a migration); a job of the same name is
-- replaced, not duplicated.
select cron.schedule('purge-deleted', '0 3 * * *', 'select public.purge_deleted()');

-- The reminder jobs (docs/TRD.md, "SMS on the server"). pg_cron runs in GMT.
-- send-due-reminders runs at 01:10 and 04:10: both are after local midnight and
-- before 08:00 in Poland, in winter and in summer. send_at holds the exact
-- hour, so the schedule never changes with the clocks. The second run picks up
-- the accounts a cut-off first run missed, and creates no duplicates. These
-- hours fit time zones from UTC-1 to UTC+3 only.
select cron.schedule('send-due-reminders', '10 1,4 * * *', $$select public.call_reminder_job('send-due-reminders')$$);
select cron.schedule('send-pending-sms', '*/5 * * * *', $$select public.call_reminder_job('send-pending-sms')$$);
-- At 08:30 there is still time to run a failed job by hand.
select cron.schedule('check-reminder-jobs', '30 8 * * *', 'select public.check_reminder_jobs()');
-- Keeps 30 days of cron's own history, which holds the failed checks.
select cron.schedule('cron-history-purge', '40 3 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '30 days'$$);
