-- pgTAP tests for the limits on the rows a phone stores: the checks on
-- profiles.reminder_offsets_days and equipment.next_due_at, and the 20 kB of
-- set_server_updated_at(). Run with `supabase test db`.
begin;

select plan(27);

insert into auth.users (id, email) values ('f1000000-0000-4000-8000-000000000001', 'limits@example.com');

-- One push with a trade next to the row under test. Later calls are later writes.
create sequence pg_temp.pushes;
grant usage on sequence pg_temp.pushes to authenticated;
create function pg_temp.push(p_table text, p_row jsonb) returns jsonb language plpgsql as $$
declare
  n bigint := nextval('pg_temp.pushes');
  v_at timestamptz := timestamptz '2030-01-01+00' + make_interval(secs => n);
begin
  return public.sync_push(jsonb_build_object(
    p_table, jsonb_build_array(p_row || jsonb_build_object('updated_at', v_at)),
    'trades', jsonb_build_array(jsonb_build_object('id', '20000000-0000-4000-8000-000000000f01',
      'name', 'Push ' || n, 'updated_at', v_at))));
end;
$$;
-- The trade of the last push is stored.
create function pg_temp.trade_stored() returns boolean language sql as $$
  select name = 'Push ' || (select last_value from pg_temp.pushes) from public.trades
  where id = '20000000-0000-4000-8000-000000000f01';
$$;
grant select on sequence pg_temp.pushes to authenticated;
create function pg_temp.ok() returns jsonb language sql immutable as $$
  select '{"stale": {}, "rejected": {}, "purged": {}}'::jsonb;
$$;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"f1000000-0000-4000-8000-000000000001","role":"authenticated"}', true);

-- ---------------------------------------------------------------------------
-- S414: reminder_offsets_days
-- ---------------------------------------------------------------------------

select is(
  pg_temp.push('profiles', jsonb_build_object('reminder_offsets_days', o::jsonb)), pg_temp.ok(),
  format('S414: %s is stored', o)
) from unnest(array['[30, 14, 7, 3, 1]', '[365, 0]', '[]']) o;

select ok(
  pg_temp.push('profiles', jsonb_build_object('reminder_offsets_days', o::jsonb)) = jsonb_build_object(
    'stale', '{}'::jsonb, 'purged', '{}'::jsonb,
    'rejected', jsonb_build_object('profiles', jsonb_build_array(jsonb_build_object(
      'id', 'f1000000-0000-4000-8000-000000000001', 'code', '23514', 'message',
      'new row for relation "profiles" violates check constraint "profiles_reminder_offsets_days_check"'))))
    and pg_temp.trade_stored(),
  format('S414: %s is one rejected row, and the trade of the push is stored', o)
) from unnest(array['[30, 14, 7, 3, 2, 1]', '[366]', '[-1]', '[7, null]', '[null]']) o;
select is(
  (select reminder_offsets_days from public.profiles), '{}'::integer[],
  'S414: the profile keeps the last list that was accepted'
);

-- ---------------------------------------------------------------------------
-- S416: next_due_at
-- ---------------------------------------------------------------------------

select is(
  public.sync_push($j${
    "service_types": [{"id": "30000000-0000-4000-8000-000000000f01", "name": "Usługa", "cycle_months": 12,
      "updated_at": "2026-01-01T00:00:00Z"}],
    "clients": [{"id": "10000000-0000-4000-8000-000000000f01", "name": "Klient", "updated_at": "2026-01-01T00:00:00Z"}]
  }$j$),
  pg_temp.ok(), 'a client and a service type'
);
create function pg_temp.equipment(p_due text) returns jsonb language sql as $$
  select pg_temp.push('equipment', jsonb_build_object('id', '40000000-0000-4000-8000-000000000f01',
    'client_id', '10000000-0000-4000-8000-000000000f01',
    'service_type_id', '30000000-0000-4000-8000-000000000f01', 'next_due_at', p_due));
$$;
select is(pg_temp.equipment(d), pg_temp.ok(), format('S416: the due date %L is stored', d))
from unnest(array['2027-01-14', null]) d;
select is(
  pg_temp.equipment(d) #>> '{rejected,equipment,0,message}',
  'new row for relation "equipment" violates check constraint "equipment_next_due_at_check"',
  format('S416: the due date %s is rejected', d)
) from unnest(array['infinity', '-infinity']) d;

-- ---------------------------------------------------------------------------
-- S421: 20 kB
-- ---------------------------------------------------------------------------

create function pg_temp.client(p_note text) returns jsonb language sql as $$
  select pg_temp.push('clients', jsonb_build_object('id', '10000000-0000-4000-8000-000000000f02',
    'name', 'Klient 2', 'note', p_note));
$$;
select is(
  pg_temp.client(repeat('x', 20480)),
  '{"stale": {}, "purged": {}, "rejected": {"clients": [{"id": "10000000-0000-4000-8000-000000000f02",
    "code": "23514", "message": "the row is larger than 20 kB"}]}}'::jsonb,
  'S421: a larger row is one rejected row with a fixed message'
);
select ok(pg_temp.trade_stored(), 'S421: and the trade of the push is stored');
select is(pg_temp.client(repeat('x', 20000)), pg_temp.ok(), 'S421: a row just under it is stored');
select is(
  pg_temp.client(repeat('x', 20480)) #>> '{rejected,clients,0,message}', 'the row is larger than 20 kB',
  'S421: an update is refused the same way'
);
-- The whole row counts, also the columns an update leaves alone, stored out of line.
select throws_ok(
  $$update public.clients set address_line = public.pii_encrypt(repeat('y', 500))
    where id = '10000000-0000-4000-8000-000000000f02'$$,
  '23514', 'the row is larger than 20 kB', 'S421: an update of another column counts the whole row'
);
select throws_ok(
  $$insert into public.trades (id, user_id, name)
    values (gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', repeat('x', 1000000))$$,
  '23514', 'the row is larger than 20 kB', 'S421: a text counts before it is compressed'
);

-- A deletion goes through: the stored row keeps its texts and is marked deleted.
select is(
  pg_temp.push('clients', jsonb_build_object('id', '10000000-0000-4000-8000-000000000f02', 'name', 'Nowa nazwa',
    'note', repeat('x', 20480), 'deleted_at', '2026-12-31T10:00:00Z')),
  pg_temp.ok(), 'S421: a larger row that deletes is accepted'
);
select results_eq(
  $$select deleted_at, updated_at = timestamptz '2030-01-01+00' + make_interval(secs => p.last_value),
      public.pii_decrypt(name), char_length(public.pii_decrypt(note))
    from public.clients, pg_temp.pushes p where id = '10000000-0000-4000-8000-000000000f02'$$,
  $$values ('2026-12-31T10:00:00Z'::timestamptz, true, 'Klient 2', 20000)$$,
  'S421: with its deletion and its time, and no text from the push'
);
select is(
  pg_temp.push('clients', jsonb_build_object('id', '10000000-0000-4000-8000-000000000f03', 'name', 'Klient 3',
    'note', repeat('x', 20480), 'deleted_at', '2026-12-31T10:00:00Z')) #>> '{rejected,clients,0,message}',
  'the row is larger than 20 kB', 'S421: a new row is refused, deleted or not'
);

-- The longest template the app takes, three bytes a character, and its other texts.
select is(
  pg_temp.push('profiles', jsonb_build_object('business_name', repeat('ż', 200), 'owner_name', repeat('ż', 200),
    'phone', '+48601234567', 'sms_template', repeat('€', 1000), 'reminder_offsets_days', '[30, 14, 7, 3, 1]'::jsonb,
    'home_lat', 52.2297, 'home_lng', 21.0122)),
  pg_temp.ok(), 'S421: a profile with the longest template is stored'
);
reset role;

-- The server's own writes pass, whatever the size, and such a row can still be deleted.
update public.clients set deleted_at = null where id = '10000000-0000-4000-8000-000000000f02';
select lives_ok(
  $$update public.clients set note = public.pii_encrypt_for(user_id, repeat('x', 30000))
    where id = '10000000-0000-4000-8000-000000000f02'$$,
  'S421: the limit is for the phone''s writes'
);
set local role authenticated;
select is(
  pg_temp.push('clients', '{"id": "10000000-0000-4000-8000-000000000f02", "deleted_at": "2026-12-31T11:00:00Z"}'),
  pg_temp.ok(), 'S421: the phone deletes a larger row of the server''s'
);
select is(
  (select deleted_at from public.clients where id = '10000000-0000-4000-8000-000000000f02'),
  '2026-12-31T11:00:00Z'::timestamptz, 'S421: and it is deleted'
);
reset role;

select * from finish();
rollback;
