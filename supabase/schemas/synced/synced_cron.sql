-- The nightly purge, 03:00 UTC (after the 02:30 waitlist purge). Runs as the
-- role that schedules it (postgres in a migration); a job of the same name is
-- replaced, not duplicated.
select cron.schedule('purge-deleted', '0 3 * * *', 'select public.purge_deleted()');
