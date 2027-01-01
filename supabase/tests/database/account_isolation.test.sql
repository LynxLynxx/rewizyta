-- pgTAP tests that one account never reaches another: A (ids aaaaaaaa-…) tries
-- everything on the rows of B (ids bbbbbbbb-…), in every table a signed-in user
-- can read, straight on the tables and through sync_push / sync_pull. The
-- tables and their links come from the catalog, so a new synced table fails the
-- second test until pg_temp.fixture() has a row for it. Run with
-- `supabase test db`.
--
-- B's free texts hold SECRET, and its prices, counts, coordinates and times of
-- day 987654, so an answer that carries one of them is easy to spot. Not marked:
-- cycle_months, done_at and the values from a fixed list (kind, platform).
begin;

select plan(22);

insert into auth.users (id, email) values
  ('aaaaaaaa-0000-4000-8000-000000000000', 'a@example.com'),
  ('bbbbbbbb-0000-4000-8000-000000000000', 'b@example.com'),
  ('cccccccc-0000-4000-8000-000000000000', 'c@example.com');

-- One row per synced table in its wire form. p_account is the first block of
-- the account's ids.
create function pg_temp.fixture(p_account text, p_text text, p_number text) returns jsonb
language sql immutable as $f$
  select replace(replace(replace($j${
    "trades": [{"id": "@A-0001-4000-8000-000000000000", "name": "@T"}],
    "service_types": [{"id": "@A-0002-4000-8000-000000000000", "trade_id": "@A-0001-4000-8000-000000000000",
      "name": "@T", "cycle_months": 12, "default_price_grosze": @N}],
    "clients": [{"id": "@A-0003-4000-8000-000000000000", "name": "@T", "phone": "@T",
      "address_line": "@T", "town": "@T", "postal_code": "@T", "lat": 49.@N, "lng": 20.@N, "note": "@T",
      "contact_id": "@T"}],
    "equipment": [{"id": "@A-0004-4000-8000-000000000000", "client_id": "@A-0003-4000-8000-000000000000",
      "service_type_id": "@A-0002-4000-8000-000000000000", "label": "@T", "count": @N, "note": "@T"}],
    "appointments": [{"id": "@A-0005-4000-8000-000000000000", "client_id": "@A-0003-4000-8000-000000000000",
      "starts_at": "2026-12-10T08:00:00.@NZ", "note": "@T"}],
    "visits": [{"id": "@A-0006-4000-8000-000000000000", "client_id": "@A-0003-4000-8000-000000000000",
      "appointment_id": "@A-0005-4000-8000-000000000000", "done_at": "2026-12-10", "price_grosze": @N,
      "note": "@T"}],
    "visit_items": [{"id": "@A-0007-4000-8000-000000000000", "visit_id": "@A-0006-4000-8000-000000000000",
      "equipment_id": "@A-0004-4000-8000-000000000000"}],
    "devices": [{"id": "@A-0008-4000-8000-000000000000", "platform": "android", "push_token": "@T"}],
    "reminders": [{"id": "@A-0009-4000-8000-000000000000", "client_id": "@A-0003-4000-8000-000000000000",
      "equipment_id": "@A-0004-4000-8000-000000000000", "appointment_id": "@A-0005-4000-8000-000000000000",
      "kind": "manual", "send_at": "2026-12-10T08:00:00.@NZ", "phone": "@T", "body": "@T"}],
    "profiles": [{"business_name": "@T", "owner_name": "@T", "phone": "@T", "sms_template": "@T",
      "home_lat": 49.@N, "home_lng": 20.@N}]
  }$j$, '@A', p_account), '@T', p_text), '@N', p_number)::jsonb;
$f$;

-- Every row of a push with these keys on top.
create function pg_temp.with_keys(p_changes jsonb, p_keys jsonb) returns jsonb language sql immutable as $$
  select jsonb_object_agg(t.key, (select jsonb_agg(r || p_keys) from jsonb_array_elements(t.value) r))
  from jsonb_each(p_changes) t;
$$;

-- Runs one statement that returns one value, as the API would: with this role
-- and these claims. Deferred foreign keys are checked too. An error comes back
-- as text and leaves nothing behind.
create function pg_temp.call_as(p_role text, p_claims text, p_sql text) returns text language plpgsql as $$
declare
  v_me constant text := current_user;
  v_answer text;
begin
  perform set_config('request.jwt.claims', p_claims, true);
  perform set_config('role', p_role, true);
  execute p_sql into v_answer;
  set constraints all immediate;
  set constraints all deferred;
  perform set_config('role', v_me, true);
  return v_answer;
exception when others then
  return format('ERROR %s %s', sqlstate, sqlerrm);
end;
$$;
create function pg_temp.as_user(p_account text, p_sql text) returns text language sql as $$
  select pg_temp.call_as('authenticated',
    format('{"sub": "%s-0000-4000-8000-000000000000", "role": "authenticated"}', p_account), p_sql);
$$;
-- An answer of sync_push or sync_pull, or the error as a JSON string.
create function pg_temp.to_answer(p_answer text) returns jsonb language sql immutable as $$
  select case when p_answer like 'ERROR %' then to_jsonb(p_answer) else p_answer::jsonb end;
$$;
create function pg_temp.push(p_account text, p_changes jsonb) returns jsonb language sql as $$
  select pg_temp.to_answer(pg_temp.as_user(p_account, format('select public.sync_push(%L)', p_changes)));
$$;

-- The tables with a user_id that a signed-in user can read.
create temporary table tables on commit drop as
select c.oid, c.relname::text as name,
  coalesce((select attname::text from pg_attribute where attrelid = c.oid and attnum = i.indkey[0]), 'user_id') as key,
  has_any_column_privilege('authenticated', c.oid, 'insert') as can_insert,
  has_any_column_privilege('authenticated', c.oid, 'update') as can_update,
  -- What the user may set on a new row.
  coalesce((select string_agg(quote_ident(attname), ', ') from pg_attribute
    where attrelid = c.oid and attnum > 0 and not attisdropped
      and has_column_privilege('authenticated', c.oid, attnum, 'insert')), 'user_id') as columns
from pg_class c
left join pg_index i on i.indrelid = c.oid and i.indisprimary
where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
  and has_any_column_privilege('authenticated', c.oid, 'select')
  and exists (select from pg_attribute where attrelid = c.oid and attname = 'user_id' and not attisdropped);

-- Every link from one of them to another: (user_id, <link>) → (user_id, id).
create temporary table links on commit drop as
select t.name, a.attname::text as link, p.name as parent
from pg_constraint c
join tables t on t.oid = c.conrelid
join tables p on p.oid = c.confrelid
join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey) and a.attname <> 'user_id'
where c.contype = 'f';

-- The rows of an account (null: everybody's), one text per table.
create function pg_temp.rows_of(p_account text) returns table (name text, content text) language plpgsql as $$
begin
  for name in select t.name from tables t loop
    execute format('select string_agg(to_jsonb(t)::text, '','' order by to_jsonb(t)::text) from public.%I t
      where $1 is null or t.user_id::text like $1 || ''%%''', name) into content using p_account;
    return next;
  end loop;
end;
$$;

-- A row of an account as stored.
create function pg_temp.stored_row(p_table text, p_account text) returns jsonb language plpgsql as $$
declare
  v_row jsonb;
begin
  execute format('select to_jsonb(t) from public.%I t where t.user_id::text like $1 || ''%%''', p_table)
  into v_row using p_account;
  return v_row;
end;
$$;
create function pg_temp.insert_sql(p_table text, p_row jsonb, p_conflict text default '') returns text
language sql as $$
  select format('with x as (insert into public.%1$I (%2$s)
      select %2$s from jsonb_populate_record(null::public.%1$I, %3$L) %4$s returning 1)
    select count(*) from x', p_table, columns, p_row, p_conflict)
  from tables where name = p_table;
$$;

-- ---------------------------------------------------------------------------
-- Both accounts hold a row everywhere
-- ---------------------------------------------------------------------------

-- profiles exist since the sign-up, so their stamp is later than now().
select is(
  (select jsonb_agg(pg_temp.push(a, pg_temp.with_keys(pg_temp.fixture(a, txt, num),
     jsonb_build_object('updated_at', '2030-01-01T00:00:00.' || num || 'Z'))))
   from (values ('aaaaaaaa', 'own', '111111'), ('bbbbbbbb', 'SECRET', '987654'),
     ('cccccccc', 'gone', '222222')) v(a, txt, num)),
  '[{"stale": {}, "rejected": {}, "purged": {}}, {"stale": {}, "rejected": {}, "purged": {}},
    {"stale": {}, "rejected": {}, "purged": {}}]'::jsonb,
  'each account pushes one row of every synced table'
);
insert into public.tombstones (id, user_id, entity) values
  ('aaaaaaaa-0010-4000-8000-000000000000', 'aaaaaaaa-0000-4000-8000-000000000000', 'clients'),
  ('bbbbbbbb-0010-4000-8000-000000000000', 'bbbbbbbb-0000-4000-8000-000000000000', 'clients');

select is(
  (select string_agg(a || ': ' || name, ', ' order by a, name)
   from unnest(array['aaaaaaaa', 'bbbbbbbb']) a, pg_temp.rows_of(a) where content is null),
  null,
  'A and B hold a row in every table a signed-in user can read'
);

-- A parent without its foreign key would not be in links, and so not tried below.
select is(
  (select string_agg(t.name || '.' || a.attname, ', ' order by t.name, a.attname)
   from tables t join pg_attribute a on a.attrelid = t.oid and a.attnum > 0 and not a.attisdropped
   where a.atttypid = 'uuid'::regtype and a.attname not in ('id', 'user_id')
     and not exists (select from links l where l.name = t.name and l.link = a.attname)),
  null,
  'every id of a parent has a foreign key'
);

create temporary table b_before on commit drop as select * from pg_temp.rows_of('bbbbbbbb');
create function pg_temp.changed_of_b() returns text language sql as $$
  select string_agg(name, ', ' order by name)
  from b_before b join pg_temp.rows_of('bbbbbbbb') n using (name) where n.content is distinct from b.content;
$$;

-- ---------------------------------------------------------------------------
-- S405: A on the tables themselves
-- ---------------------------------------------------------------------------

select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, pg_temp.as_user('aaaaaaaa',
       format('select string_agg(user_id::text, '','') from public.%I', name)) as answer from tables) x
   where answer is distinct from 'aaaaaaaa-0000-4000-8000-000000000000'),
  null,
  'A reads its own row of every table and no other'
);

-- The refusal is the policy's, or the missing grant's where A may not insert.
select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, can_insert, pg_temp.as_user('aaaaaaaa', pg_temp.insert_sql(name,
       pg_temp.stored_row(name, 'bbbbbbbb')
         || case key when 'id' then jsonb_build_object('id', gen_random_uuid()) else '{}' end)) as answer
     from tables) x
   where answer <> case when can_insert
     then format('ERROR 42501 new row violates row-level security policy for table "%s"', name)
     else format('ERROR 42501 permission denied for table %s', name) end),
  null,
  'A inserts no row in B''s name'
);
select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, pg_temp.as_user('aaaaaaaa', pg_temp.insert_sql(name,
       pg_temp.stored_row(name, 'bbbbbbbb') || '{"user_id": "aaaaaaaa-0000-4000-8000-000000000000"}', c)) as answer
     from tables, unnest(array['', format('on conflict (%I) do update set user_id = excluded.user_id', key)]) c) x
   where answer not like 'ERROR %'),
  null,
  'A takes no id of B''s, with an insert or an upsert'
);
select is(
  (select string_agg(format('%s.%s: %s', name, link, answer), '; ' order by name, link)
   from (select name, link, pg_temp.as_user('aaaaaaaa', pg_temp.insert_sql(name,
       pg_temp.stored_row(name, 'aaaaaaaa') || jsonb_build_object('id', gen_random_uuid(),
         link, pg_temp.stored_row(parent, 'bbbbbbbb') -> 'id'))) as answer
     from links) x
   where answer not like 'ERROR 23503 %'),
  null,
  'A inserts no row that points at a row of B''s, through any link'
);

-- updated_at, or user_id in a table without it, which A may not update at all.
select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, can_update, pg_temp.as_user('aaaaaaaa', format(
       'with x as (update public.%I set %s where user_id = ''bbbbbbbb-0000-4000-8000-000000000000'' returning 1)
        select count(*) from x', name,
       case when can_update then 'updated_at = ''2040-01-01''' else 'user_id = user_id' end)) as answer
     from tables) x
   where answer <> case when can_update then '0' else format('ERROR 42501 permission denied for table %s', name) end),
  null,
  'A updates no row of B''s when it asks for them'
);
select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, pg_temp.as_user('aaaaaaaa', format(
       'with x as (update public.%I set updated_at = ''2031-01-01'' returning user_id)
        select string_agg(user_id::text, '','') from x', name)) as answer
     from tables where can_update) x
   where answer is distinct from 'aaaaaaaa-0000-4000-8000-000000000000'),
  null,
  'an update without a condition reaches A''s row only'
);
select is(
  (select string_agg(name || ': ' || answer, '; ' order by name)
   from (select name, pg_temp.as_user('aaaaaaaa', format(
       'with x as (update public.%I set user_id = ''bbbbbbbb-0000-4000-8000-000000000000'' returning 1)
        select count(*) from x', name)) as answer
     from tables) x
   where answer not like 'ERROR 42501 %'),
  null,
  'A hands none of its rows to B'
);
select is(pg_temp.changed_of_b(), null, 'B''s rows are as they were');

-- ---------------------------------------------------------------------------
-- S406: A through sync_push
-- ---------------------------------------------------------------------------

create temporary table answers (test text, name text, link text, answer jsonb) on commit drop;

-- B's rows with A's values: same ids, B's user_id, B's parents, and a stamp
-- newer than, equal to and older than B's.
insert into answers (test, answer)
select 'ids', pg_temp.push('aaaaaaaa', pg_temp.with_keys(pg_temp.fixture('bbbbbbbb', 'own', '111111'),
  jsonb_build_object('user_id', 'bbbbbbbb-0000-4000-8000-000000000000', 'updated_at', stamp)))
from unnest(array['2040-01-01T00:00:00Z', '2030-01-01T00:00:00.987654Z', '2000-01-01T00:00:00Z']) stamp;

-- A row of A's with one link to B, as a new row and as a change of A's own.
insert into answers
select case when is_new then 'new' else 'changed' end, name, link, pg_temp.push('aaaaaaaa', jsonb_build_object(name,
  jsonb_build_array(pg_temp.fixture('aaaaaaaa', 'own', '111111') -> name -> 0
    || jsonb_build_object('updated_at', '2041-01-01T00:00:00Z', link, pg_temp.stored_row(parent, 'bbbbbbbb') -> 'id')
    || case when is_new then jsonb_build_object('id', gen_random_uuid()) else '{}' end)))
from links, unnest(array[true, false]) is_new;

-- profiles has no id: that row is A's own, so it is the one not refused here.
-- It is stale when A's stamp is newer.
select is(
  (select string_agg(t.name, ', ' order by t.name) from answers a, tables t
   where a.test = 'ids' and t.can_insert
     and (a.answer -> 'rejected' -> t.name -> 0 ->> 'code' is distinct from '23505'
       or a.answer -> 'stale' ? t.name or a.answer -> 'purged' ? t.name)),
  null,
  'sync_push refuses every id of B''s, whatever the stamp'
);
select is(
  (select string_agg(format('%s.%s (%s): %s', name, link, test, answer), '; ' order by name, link, test)
   from answers where link is not null
     and answer -> 'rejected' -> name -> 0 ->> 'code' is distinct from '23503'),
  null,
  'sync_push links no row of A''s to a row of B''s, new or changed'
);
select is(
  (select string_agg(answer::text, '; ') from answers
   where jsonb_typeof(answer) is distinct from 'object' or answer::text like '%SECRET%' or answer::text like '%987654%'),
  null,
  'no answer holds a value of B''s'
);
select is(pg_temp.changed_of_b(), null, 'B''s rows are still as they were');

-- ---------------------------------------------------------------------------
-- S407: A through sync_pull
-- ---------------------------------------------------------------------------

create temporary table pulls on commit drop as
select since, pg_temp.to_answer(pg_temp.as_user('aaaaaaaa', format('select public.sync_pull(%L)', since))) as answer
from unnest(array[null, '2000-01-01T00:00:00Z', '2999-01-01T00:00:00Z']) since;

select is(
  (select string_agg(coalesce(since, 'null'), ', ') from pulls
   where jsonb_typeof(answer) is distinct from 'object' or answer::text like '%SECRET%' or answer::text like '%987654%'
     or answer::text like '%bbbbbbbb-%'),
  null,
  'no pull holds an id, a tombstone or a value of B''s'
);
select is(
  (select string_agg(format('%s since %s', t.name, coalesce(since, 'null')), ', ')
   from pulls, tables t
   where t.name <> 'tombstones' and (coalesce(jsonb_array_length(answer -> 'changes' -> t.name), -1) > 0)
     = (since is not distinct from '2999-01-01T00:00:00Z')),
  null,
  '... while A''s rows of every table come with null and an old time, and none with a future one'
);
select results_eq(
  $$select since, answer -> 'purged' from pulls order by since nulls first$$,
  $$values (null, '{}'::jsonb),
    ('2000-01-01T00:00:00Z', '{"clients": ["aaaaaaaa-0010-4000-8000-000000000000"]}'::jsonb),
    ('2999-01-01T00:00:00Z', '{}'::jsonb)$$,
  '... and A''s tombstone with the old one'
);

-- ---------------------------------------------------------------------------
-- S408: no session, a broken one, and one of a deleted account
-- ---------------------------------------------------------------------------

select public.delete_account('cccccccc-0000-4000-8000-000000000000');
create temporary table all_before on commit drop as select * from pg_temp.rows_of(null);

create temporary table calls on commit drop as
select label, code, f.name, pg_temp.to_answer(pg_temp.call_as(role, claims, f.sql)) as answer
from (values
  ('no session', 'anon', '', '42501'),
  ('no claims', 'authenticated', '', '28000'),
  ('no sub', 'authenticated', '{"role": "authenticated"}', '28000'),
  ('null sub', 'authenticated', '{"sub": null, "role": "authenticated"}', '28000'),
  ('empty sub', 'authenticated', '{"sub": "", "role": "authenticated"}', '22P02'),
  ('malformed sub', 'authenticated', '{"sub": "aaaaaaaa", "role": "authenticated"}', '22P02'),
  ('deleted account', 'authenticated',
    '{"sub": "cccccccc-0000-4000-8000-000000000000", "role": "authenticated"}', null)
) s(label, role, claims, code),
(values
  ('sync_push', format('select public.sync_push(%L)', pg_temp.with_keys(
    pg_temp.fixture('cccccccc', 'gone', '222222'), '{"updated_at": "2042-01-01T00:00:00Z"}'))),
  ('sync_pull', 'select public.sync_pull(null)')
) f(name, sql);

select is(
  (select string_agg(format('%s, %s: %s', label, name, answer), '; ' order by label, name) from calls
   where label <> 'deleted account' and coalesce(answer #>> '{}', '') not like 'ERROR ' || code || ' %'),
  null,
  'both functions refuse a call without a valid sub'
);
-- The session of a deleted account may be refused as well.
select is(
  (select answer from calls
   where label = 'deleted account' and name = 'sync_pull' and jsonb_typeof(answer) <> 'string'
     and (answer -> 'purged' <> '{}' or exists (select from jsonb_each(answer -> 'changes') where value <> '[]'))),
  null,
  'a pull with the session of a deleted account returns nothing'
);
select is(
  (select string_agg(t, ', ' order by t)
   from calls, jsonb_object_keys(pg_temp.fixture('', '', '1')) t
   where label = 'deleted account' and name = 'sync_push' and jsonb_typeof(answer) <> 'string'
     and not answer -> 'rejected' ? t),
  null,
  'a push with it is rejected in every table'
);
select is(
  (select string_agg(name, ', ' order by name)
   from all_before b join pg_temp.rows_of(null) n using (name) where n.content is distinct from b.content),
  null,
  'and none of these calls changed a row of anybody''s'
);

select * from finish();
rollback;
