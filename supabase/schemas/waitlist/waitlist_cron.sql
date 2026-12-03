-- The daily purge, 02:30 UTC. Runs as the role that schedules it (postgres in
-- a migration); a job of the same name is replaced, not duplicated.
select cron.schedule('waitlist-purge', '30 2 * * *', 'select public.waitlist_purge()');
