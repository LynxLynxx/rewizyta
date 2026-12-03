-- sync_pull's server_now argument needs read committed (docs/BACKEND_SCHEMA.md,
-- "The server's side"), so it refuses any other isolation level. Its own file,
-- because the level is fixed by the transaction's first statement.
begin isolation level repeatable read;

select plan(1);

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);
select throws_ok(
  $$select public.sync_pull(null)$$,
  '0A000', 'sync_pull: needs read committed, not repeatable read',
  'sync_pull refuses repeatable read'
);

select * from finish();
rollback;
