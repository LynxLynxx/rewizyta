-- Per-user encryption of personal data (docs/BACKEND_SCHEMA.md, "Personal
-- data, encryption and retention"). Each account has its own random data key
-- in Supabase Vault, named 'pii_key:<user id>', created at sign-up. The
-- personal-data columns of the synced tables hold pgp ciphertext under that
-- key, so Studio and the column values in a dump read as ciphertext. The key
-- sits in the same database, so a backup or dump holds both and restores both:
-- deleting the key does not shred older copies, which are gone only once the
-- backups that hold them roll off. The key never leaves Postgres, and a session
-- only ever reaches its own: the lookup is by auth.uid(). The server's own jobs
-- have no session, so they name the user (the *_for functions).

-- The caller's data key. Raises when there is none (no session, or a user
-- without a key), because pgp_sym_encrypt with a null key returns null and
-- would silently blank the column. Only the two functions below call it.
create function public.pii_key()
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_key text;
begin
  select decrypted_secret into v_key
  from vault.decrypted_secrets
  where name = 'pii_key:' || (select auth.uid());

  if v_key is null then
    raise exception 'pii: no data key for this session' using errcode = '28000';
  end if;
  return v_key;
end;
$$;

-- Text in, ciphertext out; null stays null. The key is 256 random bits, so the
-- password-stretching S2K iterations would only cost time: salted, one hash.
create function public.pii_encrypt(p_plain text)
returns bytea
language sql
volatile
strict
security definer
set search_path = ''
as $$
  select extensions.pgp_sym_encrypt(p_plain, public.pii_key(), 'cipher-algo=aes256, s2k-mode=1');
$$;

-- Ciphertext in, text out; null stays null. Another user's ciphertext raises
-- "Wrong key or corrupt data".
create function public.pii_decrypt(p_cipher bytea)
returns text
language sql
stable
strict
security definer
set search_path = ''
as $$
  select extensions.pgp_sym_decrypt(p_cipher, public.pii_key());
$$;

-- The data key of the user a server job names. Raises for a null id, an unknown
-- user or a user without a key. Only the two *_for functions below call it.
create function public.pii_key_for(p_user_id uuid)
returns text
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_key text;
begin
  select decrypted_secret into v_key
  from vault.decrypted_secrets
  where name = 'pii_key:' || p_user_id;

  if v_key is null then
    raise exception 'pii: no data key for this user' using errcode = '28000';
  end if;
  return v_key;
end;
$$;

-- pii_encrypt / pii_decrypt for a named user. Not strict, and the key is fetched
-- first: the user is checked whatever the second argument is, null included.
create function public.pii_encrypt_for(p_user_id uuid, p_plain text)
returns bytea
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_key text := public.pii_key_for(p_user_id);
begin
  return extensions.pgp_sym_encrypt(p_plain, v_key, 'cipher-algo=aes256, s2k-mode=1');
end;
$$;

create function public.pii_decrypt_for(p_user_id uuid, p_cipher bytea)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_key text := public.pii_key_for(p_user_id);
begin
  return extensions.pgp_sym_decrypt(p_cipher, v_key);
end;
$$;

-- Sign-up: the user's data key, then the profile with the schema defaults, so a
-- new phone has a profile to pull, and the 30-day reminder trial: today in
-- Europe/Warsaw, every new profile's time zone, plus 30. Set only here, so it
-- never overwrites the date of a redeemed code. Runs inside the auth.users insert; if it
-- fails, the sign-up fails, which is right: there is no account without a key.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform vault.create_secret(
    encode(extensions.gen_random_bytes(32), 'base64'),
    'pii_key:' || new.id
  );
  insert into public.profiles (user_id, paid_until)
  values (new.id, (now() at time zone 'Europe/Warsaw')::date + 30);
  return new;
end;
$$;
