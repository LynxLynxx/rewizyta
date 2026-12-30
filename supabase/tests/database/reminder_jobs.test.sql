-- pgTAP tests for the reminder jobs' schedule (supabase/migrations/
-- *_schedule_reminder_jobs.sql): call_reminder_job(), check_reminder_jobs() and
-- the cron jobs. Run with `supabase test db`. A request is only a row in
-- net.http_request_queue and the rollback removes it, so nothing goes over the
-- network.
begin;

select plan(29);

-- A local database may hold entries and answers of its own; the rollback
-- restores them.
delete from vault.secrets where name in ('reminder_jobs_url', 'reminder_jobs_secret');
delete from net.http_request_queue;
delete from net._http_response;

-- ---------------------------------------------------------------------------
-- Catalog
-- ---------------------------------------------------------------------------

-- S134
select results_eq(
  $$select jobname::text, schedule, command, username from cron.job
    where jobname in ('send-due-reminders', 'send-pending-sms', 'check-reminder-jobs', 'cron-history-purge')
    order by jobname$$,
  $$values
    ('check-reminder-jobs'::text, '30 8 * * *'::text, 'select public.check_reminder_jobs()'::text, 'postgres'::text),
    ('cron-history-purge', '40 3 * * *',
      'delete from cron.job_run_details where end_time < now() - interval ''30 days''', 'postgres'),
    ('send-due-reminders', '10 1,4 * * *', 'select public.call_reminder_job(''send-due-reminders'')', 'postgres'),
    ('send-pending-sms', '*/5 * * * *', 'select public.call_reminder_job(''send-pending-sms'')', 'postgres')$$,
  'cron holds the four jobs'
);

-- S135
select is(
  (select array[count(*) filter (where t.local::date = d.day and t.local::time < time '08:00'), count(*)]
   from cron.job j
   cross join lateral unnest(string_to_array(split_part(j.schedule, ' ', 2), ',')) h(hour)
   cross join unnest(array['2027-01-15', '2027-03-28', '2027-07-15', '2027-10-31']::date[]) d(day)
   cross join lateral (
     select (d.day + make_time(h.hour::int, split_part(j.schedule, ' ', 1)::int, 0)) at time zone 'UTC'
       at time zone 'Europe/Warsaw' as local
   ) t
   where j.jobname = 'send-due-reminders'),
  array[8, 8]::bigint[],
  'both hours fall between midnight and 08:00 in Warsaw, winter, summer and both clock changes'
);

-- S136
select ok(
  not has_function_privilege(r, f, 'execute'), format('%s may not execute %s', r, f)
) from unnest(array['anon', 'authenticated', 'service_role']) r
cross join unnest(array['public.call_reminder_job(text)', 'public.check_reminder_jobs()']) f;

select is(
  (select count(*)::int from pg_proc
   where oid in ('public.call_reminder_job(text)'::regprocedure, 'public.check_reminder_jobs()'::regprocedure)
     and not prosecdef and proconfig = array['search_path=""']),
  2,
  'both are security invoker with an empty search_path'
);

-- ---------------------------------------------------------------------------
-- call_reminder_job: S133, then S132
-- ---------------------------------------------------------------------------

select is(public.call_reminder_job('send-due-reminders'), null, 'no entry: null');
select lives_ok($$select public.check_reminder_jobs()$$, 'no entry: the check passes');

select vault.create_secret('http://functions.invalid/functions/v1', 'reminder_jobs_url');
select is(public.call_reminder_job('send-due-reminders'), null, 'only the address: null');
select throws_like($$select public.check_reminder_jobs()$$, '%only one of the Vault entries%', 'only the address: the check raises');

select vault.create_secret('test-secret', 'reminder_jobs_secret');
delete from vault.secrets where name = 'reminder_jobs_url';
select vault.create_secret('not an address', 'reminder_jobs_url');
select throws_ok(
  $$select public.call_reminder_job('send-due-reminders')$$,
  'P0001', 'reminder jobs: the request for send-due-reminders was refused, check the Vault entry reminder_jobs_url',
  'a refused address is not quoted in the error'
);
delete from vault.secrets where name in ('reminder_jobs_url', 'reminder_jobs_secret');
select vault.create_secret('test-secret', 'reminder_jobs_secret');
select is(public.call_reminder_job('send-due-reminders'), null, 'only the secret: null');
select throws_like($$select public.check_reminder_jobs()$$, '%only one of the Vault entries%', 'only the secret: the check raises');
select is((select count(*)::int from net.http_request_queue), 0, 'nothing was queued');

select vault.create_secret('http://functions.invalid/functions/v1', 'reminder_jobs_url');
create temp table called as
  select f as function, public.call_reminder_job(f) as id
  from unnest(array['send-due-reminders', 'send-pending-sms']) f;
select results_eq(
  $$select c.function, q.method::text, q.url, q.headers ->> 'Authorization', q.timeout_milliseconds
    from called c join net.http_request_queue q on q.id = c.id order by c.function$$,
  $$values
    ('send-due-reminders'::text, 'POST'::text, 'http://functions.invalid/functions/v1/send-due-reminders'::text,
      'Bearer test-secret'::text, 150000),
    ('send-pending-sms', 'POST', 'http://functions.invalid/functions/v1/send-pending-sms',
      'Bearer test-secret', 150000)$$,
  'each call queues one POST with the address, the bearer header and the timeout, and returns its id'
);
select is((select count(*)::int from net.http_request_queue), 2, 'and nothing else');

-- ---------------------------------------------------------------------------
-- check_reminder_jobs (S137). now() is fixed, so every answer names its age.
-- ---------------------------------------------------------------------------

create function pg_temp.answer(p_id int, p_age interval, p_content text, p_status int default 200)
returns void language sql as $$
  insert into net._http_response (id, status_code, content, created)
  values (p_id, p_status, p_content, now() - p_age);
$$;

create function pg_temp.healthy() returns void language sql as $$
  delete from net._http_response;
  select pg_temp.answer(1, '4 hours', '{"created":0,"failed":0}');
  select pg_temp.answer(2, '5 minutes', '{"sent":1,"failed":0,"released":0,"stopped":false}');
$$;

select throws_ok(
  $$select public.check_reminder_jobs()$$,
  'P0001', 'send-due-reminders: no answer in the last 5 hours; send-pending-sms: no answer in the last 15 minutes',
  'no answer raises for both jobs'
);

select pg_temp.healthy();
select lives_ok($$select public.check_reminder_jobs()$$, 'healthy answers pass');

select pg_temp.answer(3, '6 hours', '{"error":"server_error"}', 500);
select pg_temp.answer(4, '1 minute', '{"created":1,"failed":1}', 500);
select pg_temp.answer(5, '1 minute', '<html>"created" "sent"</html>');
select pg_temp.answer(6, '1 minute', '["created","sent"]');
select pg_temp.answer(7, '1 minute', '"created"');
select pg_temp.answer(8, '1 minute', '{"sent":"\u0000"}');
select pg_temp.answer(9, '1 minute', null);
select lives_ok(
  $$select public.check_reminder_jobs()$$,
  'healthy answers pass next to a 500, answers that are not JSON objects and an empty one'
);

select pg_temp.healthy();
update net._http_response set created = now() - interval '5 hours 1 minute' where id = 1;
select throws_like($$select public.check_reminder_jobs()$$, 'send-due-reminders: no answer%', 'an old created answer raises');

select pg_temp.healthy();
update net._http_response set created = now() - interval '16 minutes' where id = 2;
select throws_like($$select public.check_reminder_jobs()$$, 'send-pending-sms: no answer%', 'an old sent answer raises');

select pg_temp.healthy();
select pg_temp.answer(3, '1 minute', '{"created":2,"failed":1}');
select throws_ok(
  $$select public.check_reminder_jobs()$$, 'P0001', 'send-due-reminders: accounts failed',
  'failed above 0 in the newest created answer raises'
);

select pg_temp.healthy();
select pg_temp.answer(3, '1 minute', '{"sent":0,"failed":0,"released":3,"stopped":true}');
select throws_ok(
  $$select public.check_reminder_jobs()$$, 'P0001', 'send-pending-sms: the run stopped early',
  'stopped in the newest sent answer raises'
);

select pg_temp.healthy();
select pg_temp.answer(3, '1 minute', '{"created":0,"failed":null}');
select pg_temp.answer(4, '1 minute', '{"sent":0}');
select throws_ok(
  $$select public.check_reminder_jobs()$$,
  'P0001', 'send-due-reminders: accounts failed; send-pending-sms: the run stopped early',
  'a null failed or a missing stopped does not pass'
);

select pg_temp.healthy();
select pg_temp.answer(3, '1 minute', '{"sent":0,"failed":2,"released":0,"stopped":false}');
select lives_ok($$select public.check_reminder_jobs()$$, 'a message the gateway refused is not a fault');

delete from vault.secrets where name in ('reminder_jobs_url', 'reminder_jobs_secret');
delete from net._http_response;
select lives_ok($$select public.check_reminder_jobs()$$, 'no entry and no answer: the check passes');

select * from finish();
rollback;
