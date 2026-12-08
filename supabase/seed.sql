-- Development data for the local stack. `supabase db reset` (and the first
-- `supabase start`) loads it after the migrations. The deploy's `supabase db
-- push` does not seed. Never run `supabase db reset --linked` (or `--db-url`)
-- without `--no-seed`, nor `db push --include-seed`, against a hosted project:
-- it would create this account, whose password is public. Invented people and
-- streets only, and the one fixture number, +48 601 234 567.
--
-- Sign in as dev@example.com / password123. On the Android emulator the host's
-- 127.0.0.1 is the emulator itself: run `adb reverse tcp:54321 tcp:54321` once
-- per emulator boot, or put http://10.0.2.2:54321 in SUPABASE_URL. After a
-- reset, clear the app's data: the old session is gone.
--
-- The rows go in through sync_push as the user, the path a phone's outbox
-- takes, so they are encrypted and checked like the real thing. Dates count from
-- today in Europe/Warsaw, so every reset gives overdue, due today, due soon,
-- later and never-serviced equipment, and a day of appointments. Ids are UUID v5
-- in the user's id: the catalogue's of its template_key and the visit items' of
-- the equipment id in the visit id, as the phone makes them.

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
) values (
  '00000000-0000-0000-0000-000000000000', 'd0000000-0000-4000-8000-000000000001',
  'authenticated', 'authenticated', 'dev@example.com',
  extensions.crypt('password123', extensions.gen_salt('bf')), now(),
  '{"provider": "email", "providers": ["email"]}', '{}', now(), now(),
  '', '', '', ''
);

insert into auth.identities (
  id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at
) values (
  gen_random_uuid(), 'd0000000-0000-4000-8000-000000000001',
  'd0000000-0000-4000-8000-000000000001', 'email',
  '{"sub": "d0000000-0000-4000-8000-000000000001", "email": "dev@example.com", "email_verified": true}',
  now(), now(), now()
);

create function pg_temp.seed_id(p_key text) returns uuid language sql immutable as $$
  select extensions.uuid_generate_v5('d0000000-0000-4000-8000-000000000001', p_key);
$$;

do $$
declare
  v_uid constant uuid := 'd0000000-0000-4000-8000-000000000001';
  v_today constant date := (now() at time zone 'Europe/Warsaw')::date;
  -- After the sign-up trigger's now(): an equal updated_at is skipped as a repeat.
  v_now constant timestamptz := clock_timestamp();
  v_rows jsonb;
  v_result jsonb;
begin
  with
    -- The default catalogue (TradeTemplate, ServiceTypeTemplate in
    -- rewizyta_models), sort_order the enum index, as copyDefaults writes it.
    trade (key, sort_order) as (values ('chimney', 0), ('gas', 1), ('boiler', 2)),
    service_type (key, trade, cycle_months, sort_order) as (values
      ('chimney_inspection', 'chimney', 12, 0),
      ('chimney_sweep_solid', 'chimney', 3, 1),
      ('chimney_sweep_gas', 'chimney', 12, 2),
      ('gas_installation_check', 'gas', 12, 3),
      ('boiler_service', 'boiler', 12, 4)
    ),
    client (key, name, phone, address_line, town, postal_code, lat, lng, note) as (values
      ('anna', 'Anna Nowak', '+48601234567', 'ul. Lipowa 5', 'Wieliczka', '32-020',
        49.9862, 20.0581, 'Klucz u sąsiadki spod 7'),
      ('piotr', 'Piotr Wiśniewski', '+48601234567', 'ul. Polna 12', 'Skawina', '32-050',
        49.9741, 19.8302, null),
      ('katarzyna', 'Katarzyna Wójcik', '+48601234567', 'ul. Słoneczna 3', 'Niepołomice',
        '32-005', 50.0377, 20.2154, 'Pies na podwórku'),
      ('tomasz', 'Tomasz Kamiński', '+48601234567', 'ul. Krótka 8', 'Kraków', '31-410',
        50.0874, 19.9612, null),
      ('wspolnota', 'Wspólnota Mieszkaniowa Ogrodowa 14', '+48601234567', 'ul. Ogrodowa 14',
        'Kraków', '31-155', 50.0662, 19.9498, 'Wejście od podwórza, klucze u zarządcy'),
      ('malgorzata', 'Małgorzata Lewandowska', '+48601234567', 'ul. Leśna 21', 'Zabierzów',
        '32-080', 50.1139, 19.8016, null),
      -- No phone: nothing to text.
      ('marek', 'Marek Zieliński', null, 'ul. Szkolna 2', 'Zielonki', '32-087',
        50.1213, 19.9247, null),
      -- No address and no equipment yet.
      ('ewa', 'Ewa Szymańska', '+48601234567', null, null, null, null, null, null)
    ),
    -- due_in_days: the next due date, in days from today (null: never serviced).
    -- The last visit is that date minus the cycle, so month ends can move the
    -- due date a day or two. earlier_visits: the history before it, one cycle apart.
    equipment (key, client, service_type, label, count, due_in_days, earlier_visits) as (values
      ('anna-komin', 'anna', 'chimney_inspection', 'Komin kuchenny', 1, -20, 1),
      ('anna-kociol', 'anna', 'boiler_service', 'Kocioł gazowy', 1, -20, 1),
      ('piotr-piec', 'piotr', 'chimney_sweep_solid', 'Przewód dymowy (piec)', 1, 0, 3),
      ('katarzyna-gaz', 'katarzyna', 'gas_installation_check', 'Instalacja gazowa', 1, 5, 0),
      ('tomasz-spaliny', 'tomasz', 'chimney_sweep_gas', 'Przewód spalinowy', 1, 14, 1),
      ('wspolnota-przewody', 'wspolnota', 'chimney_inspection', 'Przewody kominowe', 12, 45, 2),
      ('malgorzata-kociol', 'malgorzata', 'boiler_service', 'Kocioł kondensacyjny', 1, 150, 0),
      ('marek-kominek', 'marek', 'chimney_sweep_solid', 'Kominek', 1, null, 0)
    ),
    -- in_days: days from today; local_time: in Europe/Warsaw.
    appointment (client, in_days, local_time, duration_minutes, is_time_fixed, note) as (values
      ('anna', 0, time '08:00', 60, false, null),
      ('piotr', 0, time '10:00', 60, false, 'Zadzwonić pół godziny przed'),
      ('katarzyna', 0, time '13:00', 60, true, 'Klientka prosiła o tę godzinę'),
      ('tomasz', 1, time '09:00', 60, false, null),
      ('wspolnota', 1, time '11:00', 180, true, null)
    ),
    eq as (
      select e.*, s.cycle_months,
        ((v_today + e.due_in_days) - make_interval(months => s.cycle_months))::date as last_visit_at
      from equipment e join service_type s on s.key = e.service_type
    ),
    visit_item as (
      select eq.key as equipment, eq.client,
        (eq.last_visit_at - make_interval(months => k * eq.cycle_months))::date as done_at
      from eq, generate_series(0, eq.earlier_visits) k
      where eq.last_visit_at is not null
    ),
    -- One visit per client and day, covering every item serviced that day.
    visit as (
      select client, done_at, count(*) as items,
        pg_temp.seed_id('visit:' || client || ':' || done_at) as id
      from visit_item
      group by client, done_at
    )
  select jsonb_build_object(
    'trades', (select jsonb_agg(jsonb_build_object(
      'id', pg_temp.seed_id(key), 'template_key', key, 'sort_order', sort_order,
      'updated_at', v_now)) from trade),
    'service_types', (select jsonb_agg(jsonb_build_object(
      'id', pg_temp.seed_id(key), 'template_key', key, 'trade_id', pg_temp.seed_id(trade),
      'cycle_months', cycle_months, 'sort_order', sort_order, 'updated_at', v_now))
      from service_type),
    'clients', (select jsonb_agg(jsonb_build_object(
      'id', pg_temp.seed_id('client:' || key), 'name', name, 'phone', phone,
      'address_line', address_line, 'town', town, 'postal_code', postal_code,
      'lat', lat, 'lng', lng, 'note', note, 'updated_at', v_now)) from client),
    -- The due-date cache as DueDateUpdater writes it: Postgres clamps a month
    -- end like nextDue (31 January + 1 month = 28/29 February).
    'equipment', (select jsonb_agg(jsonb_build_object(
      'id', pg_temp.seed_id('equipment:' || key), 'client_id', pg_temp.seed_id('client:' || client),
      'service_type_id', pg_temp.seed_id(service_type), 'label', label, 'count', count,
      'last_visit_at', last_visit_at,
      'next_due_at', (last_visit_at + make_interval(months => cycle_months))::date,
      'updated_at', v_now)) from eq),
    'appointments', (select jsonb_agg(jsonb_build_object(
      'id', pg_temp.seed_id('appointment:' || client || ':' || in_days),
      'client_id', pg_temp.seed_id('client:' || client),
      'starts_at', (v_today + in_days + local_time) at time zone 'Europe/Warsaw',
      'duration_minutes', duration_minutes, 'is_time_fixed', is_time_fixed, 'note', note,
      'updated_at', v_now)) from appointment),
    'visits', (select jsonb_agg(jsonb_build_object(
      'id', id, 'client_id', pg_temp.seed_id('client:' || client), 'done_at', done_at,
      'price_grosze', 15000 * items, 'updated_at', v_now)) from visit),
    'visit_items', (select jsonb_agg(jsonb_build_object(
      'id', extensions.uuid_generate_v5(v.id, pg_temp.seed_id('equipment:' || i.equipment)::text),
      'visit_id', v.id, 'equipment_id', pg_temp.seed_id('equipment:' || i.equipment),
      'updated_at', v_now))
      from visit_item i join visit v using (client, done_at))
  ) into v_rows;

  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_uid, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_result := public.sync_push(v_rows);
  reset role;
  perform set_config('request.jwt.claims', '', true);

  -- sync_push reports a refused row instead of raising.
  if exists (select from jsonb_each(v_result) where value <> '{}') then
    raise exception 'seed.sql: sync_push did not take every row: %', v_result;
  end if;
end;
$$;
