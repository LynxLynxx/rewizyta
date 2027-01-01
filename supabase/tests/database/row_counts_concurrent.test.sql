-- pgTAP tests for two calls of one account at the same time, against the limits
-- of count_rows() (docs/BACKEND_SCHEMA.md, "row_counts"). The calls run in
-- their own sessions (dblink) and commit, so the test makes its own account and
-- deletes it at the end, and a leftover of a broken run at the start. Run with
-- `supabase test db`, which connects over the network.
begin;

select plan(9);

create extension if not exists dblink with schema extensions;

create function pg_temp.connect(p_name text) returns void language sql as $$
  select extensions.dblink_connect(p_name,
    'host=' || host(inet_server_addr()) || ' dbname=postgres user=postgres password=postgres');
$$;
select pg_temp.connect(c) from unnest(array['admin', 'a', 'b']) c;

create function pg_temp.remove_account() returns void language sql as $$
  select extensions.dblink_exec('admin', $q$
    delete from auth.users where id = 'f2600000-0000-4000-8000-00000000000a';
    delete from vault.secrets where name = 'pii_key:f2600000-0000-4000-8000-00000000000a';
  $q$);
$$;
select pg_temp.remove_account();

-- The account, with 49 trades and one client.
select extensions.dblink_exec('admin', $q$
  insert into auth.users (id, email)
  values ('f2600000-0000-4000-8000-00000000000a', 'rows-two@example.com');
  insert into public.trades (id, user_id, name)
  select gen_random_uuid(), 'f2600000-0000-4000-8000-00000000000a', 'Branża' from generate_series(1, 49);
  insert into public.clients (id, user_id, name, updated_at)
  values ('10000000-0000-4000-8000-00000000f260', 'f2600000-0000-4000-8000-00000000000a',
    public.pii_encrypt_for('f2600000-0000-4000-8000-00000000000a', 'Klient'), '2030-01-01T00:00:00Z');
$q$);

-- Both sessions call as the phone does.
select extensions.dblink_exec(c, $q$
  set role authenticated;
  set request.jwt.claims = '{"sub":"f2600000-0000-4000-8000-00000000000a","role":"authenticated"}';
$q$) from unnest(array['a', 'b']) c;

create temporary table b_pid on commit drop as
select pid from extensions.dblink('b', 'select pg_backend_pid()') as t(pid integer);

-- True once b waits for a lock, false when it finishes or after 10 s.
create function pg_temp.b_waits() returns boolean language plpgsql as $$
begin
  for i in 1..200 loop
    if exists (select from pg_catalog.pg_locks l join b_pid using (pid) where not l.granted) then
      return true;
    end if;
    exit when extensions.dblink_is_busy('b') = 0;
    perform pg_catalog.pg_sleep(0.05);
  end loop;
  return false;
end;
$$;

-- ---------------------------------------------------------------------------
-- S447: two inserts for the last place
-- ---------------------------------------------------------------------------

create function pg_temp.insert_trade() returns text language sql as $$
  select $q$insert into public.trades (id, user_id, name)
    values (gen_random_uuid(), 'f2600000-0000-4000-8000-00000000000a', 'Branża')$q$;
$$;
select extensions.dblink_exec('a', 'begin');
select extensions.dblink_exec('a', pg_temp.insert_trade());
select extensions.dblink_send_query('b', pg_temp.insert_trade());
select ok(pg_temp.b_waits(), 'S447: the second insert waits for the first');
select extensions.dblink_exec('a', 'commit');
select throws_ok(
  $$select * from extensions.dblink_get_result('b') as t(status text)$$,
  '23514', 'trades: an account stores at most 50 rows', 'S447: and is then refused'
);
-- The end of b's result, so it takes the next query.
select * from extensions.dblink_get_result('b') as t(status text);
select is(
  (select n from extensions.dblink('admin', $q$select count(*)::int from public.trades
    where user_id = 'f2600000-0000-4000-8000-00000000000a'$q$) as t(n integer)),
  50,
  'S447: the account holds the limit'
);

-- ---------------------------------------------------------------------------
-- S447: two pushes that write one row both finish
-- ---------------------------------------------------------------------------

-- A push of a new client and of the stored one.
create function pg_temp.push_new(p_id text) returns text language sql as $$
  select format($q$select public.sync_push('{"clients": [
    {"id": "10000000-0000-4000-8000-00000000f26%s", "name": "Nowy", "updated_at": "2030-01-02T00:00:00Z"}]}')$q$, p_id);
$$;
create function pg_temp.push_stored(p_day text) returns text language sql as $$
  select format($q$select public.sync_push('{"clients": [
    {"id": "10000000-0000-4000-8000-00000000f260", "name": "Klient", "updated_at": "2030-01-%sT00:00:00Z"}]}')$q$, p_day);
$$;
-- a stores x, b sends [y, z], a stores y: each call of a is a part of one push.
select extensions.dblink_exec('a', 'begin');
select is(
  (select r from extensions.dblink('a', pg_temp.push_new('1')) as t(r jsonb)),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb, 'S447: the first push stores a new client'
);
select extensions.dblink_send_query('b', $q$select public.sync_push('{"clients": [
  {"id": "10000000-0000-4000-8000-00000000f260", "name": "Klient", "updated_at": "2030-01-04T00:00:00Z"},
  {"id": "10000000-0000-4000-8000-00000000f262", "name": "Nowy", "updated_at": "2030-01-02T00:00:00Z"}]}')$q$);
select ok(pg_temp.b_waits(), 'S447: the second push waits');
select is(
  (select r from extensions.dblink('a', pg_temp.push_stored('03')) as t(r jsonb)),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb, 'S447: the first push changes the stored client'
);
select extensions.dblink_exec('a', 'commit');
select is(
  (select r from extensions.dblink_get_result('b') as t(r jsonb)),
  '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb, 'S447: and the second push rejects nothing'
);
select is(
  (select n from extensions.dblink('admin', $q$select n from public.row_counts
    where user_id = 'f2600000-0000-4000-8000-00000000000a' and entity = 'clients'$q$) as t(n integer)),
  3,
  'S447: both new clients are counted'
);

select extensions.dblink_disconnect(c) from unnest(array['a', 'b']) c;
select pg_temp.remove_account();
select is(
  (select n from extensions.dblink('admin', $q$select count(*)::int from public.row_counts
    where user_id = 'f2600000-0000-4000-8000-00000000000a'$q$) as t(n integer)),
  0,
  'the account of the test is gone'
);
select extensions.dblink_disconnect('admin');

select * from finish();
rollback;
