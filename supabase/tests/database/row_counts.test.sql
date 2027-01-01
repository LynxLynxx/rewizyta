-- pgTAP tests for the limits on the number of rows one account stores:
-- count_rows(), its triggers and row_counts (docs/BACKEND_SCHEMA.md,
-- "row_counts"). Two calls at the same time are in row_counts_concurrent.test.sql.
-- Run with `supabase test db`.
begin;

select plan(51);

insert into auth.users (id, email) values
  ('f2000000-0000-4000-8000-00000000000a', 'rows-a@example.com'),
  ('f2000000-0000-4000-8000-00000000000b', 'rows-b@example.com'),
  ('f2000000-0000-4000-8000-00000000000c', 'rows-c@example.com'),
  ('f2000000-0000-4000-8000-00000000000d', 'rows-d@example.com'),
  ('f2000000-0000-4000-8000-00000000000e', 'rows-e@example.com');

create temporary table limits (entity text, n integer) on commit drop;
insert into limits values ('clients', 5000), ('equipment', 20000), ('visits', 50000),
  ('appointments', 50000), ('visit_items', 100000), ('service_types', 500), ('trades', 50),
  ('devices', 100), ('reminders', 100000);
grant select on limits to authenticated;

create function pg_temp.sign_in(p_account text) returns void language sql as $$
  select set_config('request.jwt.claims', format(
    '{"sub":"f2000000-0000-4000-8000-00000000000%s","role":"authenticated"}', p_account), true);
$$;
create function pg_temp.ok() returns jsonb language sql immutable as $$
  select '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb;
$$;
-- An insert of p_rows trades for the signed-in account.
create function pg_temp.trades(p_rows integer) returns text language sql as $$
  select format($q$insert into public.trades (id, user_id, name)
    select gen_random_uuid(), (select auth.uid()), 'Branża' from generate_series(1, %s)$q$, p_rows);
$$;
-- Moves a counter, as postgres, instead of storing thousands of rows.
create function pg_temp.set_counter(p_account text, p_entity text, p_n integer) returns void
language sql as $$
  insert into public.row_counts (user_id, entity, n)
  values (('f2000000-0000-4000-8000-00000000000' || p_account)::uuid, p_entity, p_n)
  on conflict (user_id, entity) do update set n = excluded.n;
$$;
-- (counter, stored rows) of one account's table.
create function pg_temp.counts(p_account text, p_table text) returns text language plpgsql as $$
declare
  v_user uuid := 'f2000000-0000-4000-8000-00000000000' || p_account;
  v_counts text;
begin
  execute format('select (select n from public.row_counts where user_id = $1 and entity = %L)
      || '' of '' || count(*) from public.%I where user_id = $1', p_table, p_table)
  into v_counts using v_user;
  return v_counts;
end;
$$;
-- As a purge finds a row deleted 31 days ago. The trigger would stamp now(), so
-- it is off meanwhile. The counter's last count moves back too: in one
-- transaction now() does not move, and the purge must be newer than it.
create function pg_temp.age_deleted(p_table text) returns void language plpgsql as $$
begin
  set constraints all immediate;
  execute format('alter table public.%I disable trigger set_server_updated_at', p_table);
  execute format('update public.%I set server_updated_at = now() - interval ''31 days''
    where deleted_at is not null', p_table);
  execute format('alter table public.%I enable trigger set_server_updated_at', p_table);
  set constraints all deferred;
  update public.row_counts set counted_at = now() - interval '1 day';
end;
$$;

-- ---------------------------------------------------------------------------
-- S445: the limits, and every synced table has one
-- ---------------------------------------------------------------------------

select results_eq(
  $$select c.relname::text collate "default", split_part(encode(t.tgargs, 'escape'), '\000', 1)::integer
    from pg_trigger t join pg_class c on c.oid = t.tgrelid
    where t.tgfoid = 'public.count_rows()'::regprocedure order by 1$$,
  $$select entity, n from limits order by 1$$,
  'S445: the limits of the triggers are the documented ones'
);

-- The synced tables are the ones with set_server_updated_at. profiles has no
-- limit: one row per account, made at sign-up, and no insert grant.
select is(
  (select string_agg(s.tgrelid::regclass::text, ', ' order by 1)
   from pg_trigger s
   where s.tgfoid = 'public.set_server_updated_at()'::regprocedure
     and s.tgrelid <> 'public.profiles'::regclass
     and not exists (
       select from pg_trigger t
       where t.tgrelid = s.tgrelid and t.tgfoid = 'public.count_rows()'::regprocedure
         -- After insert, for each row.
         and t.tgtype = 5 and t.tgenabled = 'O'
     )),
  null,
  'S445: every synced table but profiles counts its inserts'
);

select ok(
  not has_table_privilege(r, 'public.row_counts', p),
  format('S445: %s has no %s on row_counts', r, p)
) from unnest(array['anon', 'authenticated', 'service_role']) r,
  unnest(array['select', 'insert', 'update', 'delete']) p;

-- Every table at its limit less one, with the parents of the new rows stored.
create function pg_temp.rows(p_i integer) returns jsonb language sql immutable as $f$
  select replace($j${
    "trades": [{"id": "20000000-0000-4000-8000-00000000f20@"}],
    "service_types": [{"id": "30000000-0000-4000-8000-00000000f20@", "cycle_months": 12}],
    "clients": [{"id": "10000000-0000-4000-8000-00000000f20@"}],
    "equipment": [{"id": "40000000-0000-4000-8000-00000000f20@",
      "client_id": "10000000-0000-4000-8000-00000000f209",
      "service_type_id": "30000000-0000-4000-8000-00000000f209"}],
    "appointments": [{"id": "50000000-0000-4000-8000-00000000f20@",
      "client_id": "10000000-0000-4000-8000-00000000f209", "starts_at": "2030-01-01T08:00:00Z"}],
    "visits": [{"id": "60000000-0000-4000-8000-00000000f20@",
      "client_id": "10000000-0000-4000-8000-00000000f209", "done_at": "2030-01-01"}],
    "visit_items": [{"id": "70000000-0000-4000-8000-00000000f20@",
      "visit_id": "60000000-0000-4000-8000-00000000f209",
      "equipment_id": "40000000-0000-4000-8000-00000000f20@"}],
    "devices": [{"id": "80000000-0000-4000-8000-00000000f20@", "platform": "android"}],
    "reminders": [{"id": "90000000-0000-4000-8000-00000000f20@",
      "client_id": "10000000-0000-4000-8000-00000000f209", "kind": "manual",
      "send_at": "2030-01-01T08:00:00Z", "phone": "+48601234567", "body": "Treść"}]
  }$j$, '@', p_i::text)::jsonb;
$f$;
-- The rows p_ids of each table, each with a name and a time.
create function pg_temp.changes(variadic p_ids integer[]) returns jsonb language sql as $$
  select jsonb_object_agg(entity, rows) from (
    select t.key as entity, jsonb_agg(t.value -> 0
      || '{"name": "Nazwa", "updated_at": "2030-01-01T00:00:00Z"}' order by i) as rows
    from unnest(p_ids) i, jsonb_each(pg_temp.rows(i)) t
    group by t.key
  ) x;
$$;

set local role authenticated;
select pg_temp.sign_in('a');
-- Row 9 of every table, and a second equipment for the second visit item.
select is(public.sync_push(pg_temp.changes(9)), pg_temp.ok(), 'the parents');
select is(
  public.sync_push(jsonb_build_object('equipment', jsonb_build_array(pg_temp.changes(9) -> 'equipment' -> 0
    || '{"id": "40000000-0000-4000-8000-00000000f201"}'))),
  pg_temp.ok(), 'a second equipment'
);
select is(
  public.sync_push(jsonb_build_object('equipment', jsonb_build_array(pg_temp.changes(9) -> 'equipment' -> 0
    || '{"id": "40000000-0000-4000-8000-00000000f202"}'))),
  pg_temp.ok(), 'and a third'
);
reset role;
select pg_temp.set_counter('a', entity, n - 1) from limits;
set local role authenticated;
-- Rows 3 and 4: the first of each table fits, the second does not. The visit
-- items link equipment 1 and 2.
select is(
  public.sync_push(replace(replace(pg_temp.changes(3, 4)::text,
      '"equipment_id": "40000000-0000-4000-8000-00000000f203"', '"equipment_id": "40000000-0000-4000-8000-00000000f201"'),
      '"equipment_id": "40000000-0000-4000-8000-00000000f204"', '"equipment_id": "40000000-0000-4000-8000-00000000f202"')::jsonb),
  (select jsonb_build_object('stale', '{}'::jsonb, 'purged', '{}'::jsonb, 'rejected',
    jsonb_object_agg(l.entity, jsonb_build_array(jsonb_build_object(
      'id', pg_temp.rows(4) -> l.entity -> 0 -> 'id', 'code', '23514',
      'message', format('%s: an account stores at most %s rows', l.entity, l.n)))))
    from limits l),
  'S445: every table stores its last row and refuses the next'
);
reset role;

-- ---------------------------------------------------------------------------
-- S446: the row over the limit is refused on its own
-- ---------------------------------------------------------------------------

set local role authenticated;
select pg_temp.sign_in('b');
select lives_ok(pg_temp.trades(48), 'S445: 48 trades are stored');
select is(
  public.sync_push('{"trades": [{"id": "20000000-0000-4000-8000-00000000f2b0", "name": "Pierwsza",
    "updated_at": "2030-01-01T00:00:00Z"}]}'),
  pg_temp.ok(), 'the 49th trade'
);
select is(
  public.sync_push('{
    "trades": [
      {"id": "20000000-0000-4000-8000-00000000f2b1", "name": "Druga", "updated_at": "2030-01-01T00:00:00Z"},
      {"id": "20000000-0000-4000-8000-00000000f2b2", "name": "Trzecia", "updated_at": "2030-01-01T00:00:00Z"},
      {"id": "20000000-0000-4000-8000-00000000f2b3", "name": "Czwarta", "updated_at": "2030-01-01T00:00:00Z"}],
    "clients": [{"id": "10000000-0000-4000-8000-00000000f2b1", "name": "Klient", "updated_at": "2030-01-01T00:00:00Z"}]
  }'),
  '{"stale": {}, "purged": {}, "rejected": {"trades": [
    {"id": "20000000-0000-4000-8000-00000000f2b2", "code": "23514", "message": "trades: an account stores at most 50 rows"},
    {"id": "20000000-0000-4000-8000-00000000f2b3", "code": "23514", "message": "trades: an account stores at most 50 rows"}
  ]}}'::jsonb,
  'S446: one trade is stored and the two over the limit are rejected'
);
select ok(
  exists (select from public.clients where id = '10000000-0000-4000-8000-00000000f2b1'),
  'S446: the client of the same push is stored'
);
reset role;
select is(pg_temp.counts('b', 'trades'), '50 of 50', 'S446: the counter holds the stored rows');
set local role authenticated;
select is(
  public.sync_push('{"trades": [
    {"id": "20000000-0000-4000-8000-00000000f2b0", "name": "Nowa nazwa", "updated_at": "2030-01-02T00:00:00Z"},
    {"id": "20000000-0000-4000-8000-00000000f2b1", "name": "Druga", "updated_at": "2030-01-02T00:00:00Z",
      "deleted_at": "2030-01-02T00:00:00Z"}]}'),
  pg_temp.ok(), 'S446: at the limit a stored row is changed and another deleted'
);
select lives_ok(
  $$insert into public.trades (id, user_id, name)
    values ('20000000-0000-4000-8000-00000000f2b0', (select auth.uid()), 'Upsert')
    on conflict (id) do update set name = excluded.name$$,
  'S446: an upsert of a stored row through the Data API too'
);
select lives_ok(
  $$insert into public.trades (id, user_id, name)
    values ('20000000-0000-4000-8000-00000000f2b0', (select auth.uid()), 'Drugi raz')
    on conflict (id) do nothing$$,
  'S446: and an insert of one that does nothing'
);
select throws_ok(
  pg_temp.trades(1), '23514', 'trades: an account stores at most 50 rows',
  'S445: a soft-deleted row counts'
);
reset role;
select is(pg_temp.counts('b', 'trades'), '50 of 50', 'S446: none of them is counted again');

-- ---------------------------------------------------------------------------
-- S447: direct inserts through the Data API
-- ---------------------------------------------------------------------------

set local role authenticated;
select pg_temp.sign_in('c');
select lives_ok(pg_temp.trades(49), 'S445: the rows of another account do not count');
select throws_ok(
  pg_temp.trades(2), '23514', 'trades: an account stores at most 50 rows',
  'S447: a direct insert of several rows over the limit is refused whole'
);
select lives_ok(pg_temp.trades(1), 'S447: one more row fits');
select throws_ok(
  pg_temp.trades(1), '23514', 'trades: an account stores at most 50 rows',
  'S447: a direct insert over the limit is refused'
);
reset role;
select is(pg_temp.counts('c', 'trades'), '50 of 50', 'S447: the counter holds the stored rows');

-- ---------------------------------------------------------------------------
-- S449: the server's jobs are not limited
-- ---------------------------------------------------------------------------

select lives_ok(
  $$insert into public.trades (id, user_id, name)
    values ('20000000-0000-4000-8000-00000000f2c1', 'f2000000-0000-4000-8000-00000000000c', 'Serwer')$$,
  'S449: postgres inserts past the limit'
);
set local role service_role;
select lives_ok(
  $$insert into public.trades (id, user_id, name)
    values ('20000000-0000-4000-8000-00000000f2c2', 'f2000000-0000-4000-8000-00000000000c', 'Serwer')$$,
  'S449: the service role too'
);
reset role;
select is(pg_temp.counts('c', 'trades'), '52 of 52', 'S449: and the rows are counted');
set local role authenticated;
select throws_ok(
  pg_temp.trades(1), '23514', 'trades: an account stores at most 50 rows',
  'S449: the phone is then refused'
);
select is(
  public.sync_push('{"trades": [{"id": "20000000-0000-4000-8000-00000000f2c1", "name": "Zmiana",
    "updated_at": "2099-01-01T00:00:00Z"}]}'),
  pg_temp.ok(), 'S449: and can still change a row'
);
reset role;

-- One statement of the server for two accounts.
insert into public.trades (id, user_id, name)
select gen_random_uuid(), ('f2000000-0000-4000-8000-00000000000' || a)::uuid, 'Serwer'
from unnest(array['d', 'e', 'd', 'e', 'e']) a;
select results_eq(
  $$select pg_temp.counts('d', 'trades'), pg_temp.counts('e', 'trades')$$,
  $$values ('2 of 2', '3 of 3')$$,
  'S449: rows of two accounts in one statement are counted per account'
);

-- ---------------------------------------------------------------------------
-- S446: a row that is counted and then rolled back
-- ---------------------------------------------------------------------------

-- After count_rows by name, so the row is already counted when it fails.
create function pg_temp.refuse() returns trigger language plpgsql as $$
begin
  raise exception 'refused';
end;
$$;
create trigger zz_refuse after insert on public.trades
  for each row when (new.id = '20000000-0000-4000-8000-00000000f2a2') execute function pg_temp.refuse();
set local role authenticated;
select pg_temp.sign_in('d');
select is(
  public.sync_push('{
    "trades": [
      {"id": "20000000-0000-4000-8000-00000000f2a1", "name": "Przed", "updated_at": "2030-01-01T00:00:00Z"},
      {"id": "20000000-0000-4000-8000-00000000f2a2", "name": "Odrzucona", "updated_at": "2030-01-01T00:00:00Z"},
      {"id": "20000000-0000-4000-8000-00000000f2a3", "name": "Po", "updated_at": "2030-01-01T00:00:00Z"}],
    "devices": [{"id": "80000000-0000-4000-8000-00000000f2a1", "platform": "android",
      "updated_at": "2030-01-01T00:00:00Z"}]
  }') #>> '{rejected,trades,0,id}',
  '20000000-0000-4000-8000-00000000f2a2', 'S446: one row of the push fails after it was counted'
);
reset role;
drop trigger zz_refuse on public.trades;
select is(pg_temp.counts('d', 'trades'), '4 of 4', 'S446: the next row of that table is counted right');
select is(pg_temp.counts('d', 'devices'), '1 of 1', 'S446: and the next table');

-- ---------------------------------------------------------------------------
-- S448: the purge makes room, account deletion leaves nothing
-- ---------------------------------------------------------------------------

set local role authenticated;
select pg_temp.sign_in('b');
update public.trades set deleted_at = now()
where id in (select id from public.trades where deleted_at is null limit 2);
reset role;
select pg_temp.age_deleted('trades');
select public.purge_deleted();
set local role authenticated;
-- Three are deleted: the one above and two more. Fewer than that go in first,
-- then the rest as a later call would: transaction settings are gone.
select lives_ok(pg_temp.trades(2), 'S448: after the purge removes 3 rows, 2 new ones fit');
reset role;
select is(pg_temp.counts('b', 'trades'), '49 of 49', 'S448: and are counted once each');
select set_config('rewizyta.row_count', '', true);
set local role authenticated;
select lives_ok(pg_temp.trades(1), 'S448: the third fits in a later call');
select throws_ok(
  pg_temp.trades(1), '23514', 'trades: an account stores at most 50 rows', 'S448: and no more'
);
select pg_temp.sign_in('c');
select throws_ok(
  pg_temp.trades(1), '23514', 'trades: an account stores at most 50 rows',
  'S448: another account''s purge makes no room'
);
reset role;
select is(pg_temp.counts('b', 'trades'), '50 of 50', 'S448: the counter holds the stored rows');

-- Rows a purge removes by cascade: the four equipment of account A's client.
select pg_temp.set_counter('a', 'equipment', 20000);
update public.clients set deleted_at = now() where id = '10000000-0000-4000-8000-00000000f209';
select pg_temp.age_deleted('clients');
select public.purge_deleted();
set local role authenticated;
select pg_temp.sign_in('a');
select lives_ok(
  $$insert into public.equipment (id, user_id, client_id, service_type_id)
    values ('40000000-0000-4000-8000-00000000f205', (select auth.uid()),
      '10000000-0000-4000-8000-00000000f203', '30000000-0000-4000-8000-00000000f209')$$,
  'S448: rows removed by cascade make room too'
);
reset role;
select is(
  pg_temp.counts('a', 'equipment'), '19997 of 1', 'S448: the counter drops by the four removed'
);

set local role service_role;
select public.delete_account('f2000000-0000-4000-8000-00000000000a');
reset role;
delete from auth.users where id = 'f2000000-0000-4000-8000-00000000000b';
select is(
  (select count(*)::int from public.row_counts where user_id in
    ('f2000000-0000-4000-8000-00000000000a', 'f2000000-0000-4000-8000-00000000000b')),
  0,
  'S448: a deleted account leaves no counter'
);

select * from finish();
rollback;
