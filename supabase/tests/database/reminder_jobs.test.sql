-- pgTAP tests for the reminder jobs' schedule (supabase/migrations/
-- *_schedule_reminder_jobs.sql): call_reminder_job(), check_reminder_jobs() and
-- the cron jobs, and reminder_jobs_status() (*_reminder_jobs_status.sql), which
-- reads the check's stored result. Run with `supabase test db`. A request is only a row in
-- net.http_request_queue and the rollback removes it, so nothing goes over the
-- network.
begin;

select plan(52);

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

-- ---------------------------------------------------------------------------
-- reminder_jobs_status (S201-S205). The history is emptied, the rollback
-- restores it. runid is given: postgres has no usage on cron's sequence.
-- ---------------------------------------------------------------------------

delete from cron.job_run_details;

create function pg_temp.run(
  p_runid bigint, p_message text, p_status text default 'failed', p_age interval default '1 hour'
) returns void language sql as $$
  insert into cron.job_run_details (runid, jobid, status, return_message, start_time)
  select p_runid, jobid, p_status, p_message, now() - p_age
  from cron.job where jobname = 'check-reminder-jobs';
$$;

-- The only run, asked as the workflow asks.
create function pg_temp.status_of(p_message text, p_status text default 'failed', p_age interval default '1 hour')
returns text language plpgsql as $$
declare
  v_answer text;
begin
  delete from cron.job_run_details;
  perform pg_temp.run(-1, p_message, p_status, p_age);
  set local role anon;
  v_answer := public.reminder_jobs_status();
  reset role;
  return v_answer;
end;
$$;

-- S204
select is(public.reminder_jobs_status(), 'not set up', 'no entry and no run');
select is(pg_temp.status_of('ERROR:  send-due-reminders: accounts failed'), 'not set up', 'no entry and a failed run');

select vault.create_secret('http://functions.invalid/functions/v1', 'reminder_jobs_url');
select is(
  pg_temp.status_of('ERROR:  reminder jobs: only one of the Vault entries reminder_jobs_url and reminder_jobs_secret exists'),
  'reminder jobs: only one of the Vault entries reminder_jobs_url and reminder_jobs_secret exists',
  'one entry is set up: the check''s own text about it comes through'
);
delete from vault.secrets where name = 'reminder_jobs_url';
select vault.create_secret('test-secret', 'reminder_jobs_secret');
select is(
  pg_temp.status_of('ERROR:  reminder jobs: only one of the Vault entries reminder_jobs_url and reminder_jobs_secret exists'),
  'reminder jobs: only one of the Vault entries reminder_jobs_url and reminder_jobs_secret exists',
  'only the secret is set up too'
);
select vault.create_secret('http://functions.invalid/functions/v1', 'reminder_jobs_url');

-- S201
select is(pg_temp.status_of('1 row', 'succeeded'), 'ok', 'a succeeded run: ok, for anon');
select pg_temp.run(-2, 'ERROR:  send-due-reminders: accounts failed', p_age => '2 hours');
select is(public.reminder_jobs_status(), 'ok', 'an older failed run changes nothing');

-- S202
select is(
  pg_temp.status_of(E'ERROR:  send-due-reminders: accounts failed\nCONTEXT:  PL/pgSQL function public.check_reminder_jobs() line 53 at RAISE\n'),
  'send-due-reminders: accounts failed',
  'the raised text only, without the context'
);
select is(
  pg_temp.status_of(E'ERROR:  send-due-reminders: accounts failed; send-pending-sms: the run stopped early\nCONTEXT:  x\n'),
  'send-due-reminders: accounts failed; send-pending-sms: the run stopped early',
  'both reasons'
);
select is(
  pg_temp.status_of(E'ERROR:  send-pending-sms: the run stopped early\r\nCONTEXT:  x'),
  'send-pending-sms: the run stopped early',
  'a carriage return ends the text too'
);
select is(pg_temp.status_of(m), 'check-reminder-jobs: failed', format('failed with %L: nothing of it is passed on', m))
from unnest(array[
  E'ERROR:  permission denied for table x\n',
  '',
  null,
  'ERROR:  invalid input: "ERROR:  send-due-reminders: x"',
  E'ERROR:  permission denied for table x\nERROR:  send-due-reminders: x',
  E'ERROR:  permission denied for table x\nsend-pending-sms: x'
]) m;

-- S203
delete from cron.job_run_details;
select is(public.reminder_jobs_status(), 'check-reminder-jobs: did not run', 'no run');
select is(
  pg_temp.status_of('1 row', 'succeeded', '24 hours 1 minute'), 'check-reminder-jobs: did not run',
  'a run of 24 hours and 1 minute ago does not count'
);
select is(pg_temp.status_of(null, 'running'), 'check-reminder-jobs: not finished', 'a running run');

-- S205
select is(has_function_privilege(r, 'public.reminder_jobs_status()', 'execute'), r = 'anon', format('%s and reminder_jobs_status()', r))
from unnest(array['anon', 'authenticated', 'service_role']) r;
set local role anon;
select throws_ok($$select public.check_reminder_jobs()$$, '42501', null, 'anon still may not run the check');
select throws_ok($$select * from cron.job_run_details$$, '42501', null, 'nor read the history');
reset role;

select * from finish();
rollback;
