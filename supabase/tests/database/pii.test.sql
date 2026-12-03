-- pgTAP tests for the per-user data key and pii_encrypt / pii_decrypt
-- (supabase/migrations/*_synced_tables.sql). Run with `supabase test db`.
begin;

select plan(23);

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@example.com'),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@example.com');

-- ---------------------------------------------------------------------------
-- Sign-up
-- ---------------------------------------------------------------------------

select is(
  (select count(*)::int from vault.secrets where name = 'pii_key:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  1,
  'sign-up creates the data key in Vault'
);
select is(
  (select length(decode(decrypted_secret, 'base64')) from vault.decrypted_secrets
   where name = 'pii_key:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  32,
  'the key is 256 bits'
);
select isnt(
  (select decrypted_secret from vault.decrypted_secrets where name = 'pii_key:aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  (select decrypted_secret from vault.decrypted_secrets where name = 'pii_key:bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  'each account has its own key'
);
select results_eq(
  $$select route_mode, reminder_offsets_days, sms_balance, paid_until, slots_per_day, slot_minutes,
      work_start, work_end, timezone, travel_speed_kmh, sms_template like 'Dzień dobry {imie}, %'
    from public.profiles where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  $$values ('nearest_neighbour', '{30,7}'::integer[], 0, null::date, 8, 60,
      '08:00'::time, '16:00'::time, 'Europe/Warsaw', 40, true)$$,
  'sign-up creates the profile with the schema defaults'
);

-- ---------------------------------------------------------------------------
-- Privileges
-- ---------------------------------------------------------------------------

select ok(
  not has_function_privilege('anon', 'public.pii_encrypt(text)', 'execute')
    and not has_function_privilege('anon', 'public.pii_decrypt(bytea)', 'execute'),
  'anon cannot encrypt or decrypt'
);
select ok(
  has_function_privilege('authenticated', 'public.pii_encrypt(text)', 'execute')
    and has_function_privilege('authenticated', 'public.pii_decrypt(bytea)', 'execute'),
  'a signed-in user can encrypt and decrypt'
);
select ok(
  not has_function_privilege('anon', 'public.pii_key()', 'execute')
    and not has_function_privilege('authenticated', 'public.pii_key()', 'execute')
    and not has_function_privilege('service_role', 'public.pii_key()', 'execute'),
  'nobody but the owner reads a key'
);
select ok(
  not has_function_privilege('service_role', 'public.pii_encrypt(text)', 'execute')
    and not has_function_privilege('service_role', 'public.pii_decrypt(bytea)', 'execute'),
  'the service role, which has no user, cannot encrypt or decrypt'
);
select ok(
  not has_function_privilege('authenticated', 'public.handle_new_user()', 'execute'),
  'only the auth.users trigger runs handle_new_user'
);

set local role anon;
select throws_ok(
  $$select public.pii_encrypt('x')$$, '42501', 'permission denied for function pii_encrypt',
  'anon is refused at the door'
);
reset role;

-- ---------------------------------------------------------------------------
-- As A
-- ---------------------------------------------------------------------------

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","role":"authenticated"}', true);

select is(public.pii_decrypt(public.pii_encrypt('+48601234567')), '+48601234567', 'encrypt then decrypt round-trips');
select is(public.pii_decrypt(public.pii_encrypt('Jan Kowalski – Łańcut')), 'Jan Kowalski – Łańcut', 'non-ASCII text round-trips');
select is(public.pii_decrypt(public.pii_encrypt('50.0412')), '50.0412', 'a coordinate as text round-trips');
select is(public.pii_encrypt(null), null, 'null encrypts to null');
select is(public.pii_decrypt(null), null, 'null decrypts to null');
select isnt(public.pii_encrypt('+48601234567'), public.pii_encrypt('+48601234567'), 'the same text never gives the same ciphertext');
select is(
  position(convert_to('601234567', 'UTF8') in public.pii_encrypt('+48601234567')),
  0,
  'the ciphertext does not contain the text'
);

select throws_ok(
  $$select decrypted_secret from vault.decrypted_secrets$$, '42501', 'permission denied for schema vault',
  'a signed-in user cannot read Vault'
);

-- A's ciphertext, kept for B in a setting (it survives the role switch).
select set_config('test.cipher', encode(public.pii_encrypt('+48601234567'), 'base64'), true);
select is(
  public.pii_decrypt(decode(current_setting('test.cipher'), 'base64')),
  '+48601234567',
  'A decrypts the ciphertext B will try'
);

-- ---------------------------------------------------------------------------
-- As B
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '{"sub":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","role":"authenticated"}', true);

select throws_ok(
  $$select public.pii_decrypt(decode(current_setting('test.cipher'), 'base64'))$$,
  '39000', 'Wrong key or corrupt data',
  'B cannot decrypt A''s ciphertext'
);
select is(public.pii_decrypt(public.pii_encrypt('Anna Nowak')), 'Anna Nowak', 'B round-trips with its own key');

-- ---------------------------------------------------------------------------
-- No user, no key
-- ---------------------------------------------------------------------------

select set_config('request.jwt.claims', '', true);
select throws_ok(
  $$select public.pii_encrypt('x')$$, '28000', 'pii: no data key for this session',
  'without a session encryption raises instead of returning null'
);
select set_config('request.jwt.claims', '{"sub":"cccccccc-cccc-4ccc-8ccc-cccccccccccc","role":"authenticated"}', true);
select throws_ok(
  $$select public.pii_decrypt(decode(current_setting('test.cipher'), 'base64'))$$,
  '28000', 'pii: no data key for this session',
  'a user without a key cannot decrypt'
);

reset role;

select * from finish();
rollback;
