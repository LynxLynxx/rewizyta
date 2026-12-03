-- Deletes an account in one transaction (docs/TRD.md, "Account export and
-- deletion"):
--   1. every pending reminder is cancelled;
--   2. every row of the user's in the synced tables is hard-deleted (the one
--      physical delete besides the 30-day purge);
--   3. the user's Vault key is dropped, which crypto-shreds the ciphertext left
--      in backups;
--   4. the user's entries in Supabase Auth's audit log are deleted;
--   5. the auth user is deleted, which ends every session;
--   6. the deletion is recorded by the hash of the id.
-- The delete-account edge function and the operator's delete_account_by_email
-- both run it.
--
-- Safe to run again: a retry finds nothing left and keeps the first
-- account_deletions row. A row that a second phone pushes meanwhile waits for
-- the auth user's row lock and then fails its foreign key, or, if it committed
-- first, goes with the auth user's on-delete cascade.
--
-- Security definer: Vault, the hard delete and the auth schema need the owner.
-- Only the service role may call it (account_security.sql); it trusts
-- p_user_id, which the edge function takes from the caller's verified token.
create function public.delete_account(
  p_user_id uuid,
  p_reason text default null,
  p_requested_at timestamptz default now()
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_email text;
begin
  if p_user_id is null then
    raise exception 'delete_account: no user id' using errcode = '22004';
  end if;

  select email into v_email from auth.users where id = p_user_id;

  -- Nothing goes out for an account that is gone. An M6 sender holding one of
  -- these rows is waited for.
  update public.reminders set status = 'cancelled'
  where user_id = p_user_id and status = 'pending';

  -- Children first, so no cascade does the work twice.
  delete from public.visit_items where user_id = p_user_id;
  delete from public.reminders where user_id = p_user_id;
  delete from public.visits where user_id = p_user_id;
  delete from public.appointments where user_id = p_user_id;
  delete from public.equipment where user_id = p_user_id;
  delete from public.clients where user_id = p_user_id;
  delete from public.service_types where user_id = p_user_id;
  delete from public.trades where user_id = p_user_id;
  delete from public.devices where user_id = p_user_id;
  delete from public.profiles where user_id = p_user_id;

  delete from vault.secrets where name = 'pii_key:' || p_user_id;

  -- The audit log names a user by id and by address: actor_id and
  -- actor_username on the user's own events (sign-up, login, token refresh,
  -- password change, logout), traits.user_id and traits.user_email on the
  -- admin API's. An entry goes when any string in its payload, at any depth,
  -- is the id or the address in any case, so a key GoTrue adds later is
  -- covered too. It scans the whole table, which has no index on the payload;
  -- the nightly 30-day purge keeps the table small.
  delete from auth.audit_log_entries e
  where exists (
    select 1 from jsonb_path_query(e.payload::jsonb, 'strict $.**') v
    where jsonb_typeof(v) = 'string' and lower(v #>> '{}') in (p_user_id::text, lower(v_email))
  );

  delete from auth.users where id = p_user_id;

  insert into public.account_deletions (user_id_hash, requested_at, completed_at, reason)
  values (
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_user_id::text, 'UTF8')), 'hex'),
    p_requested_at,
    pg_catalog.clock_timestamp(),
    p_reason
  )
  on conflict (user_id_hash) do nothing;
end;
$$;

-- The same deletion for a request by e-mail (`/usun-konto/`), which the
-- operator runs after the address confirmed it: one command (the runbook is in
-- supabase/README.md). Raises P0002 when no account has the address.
create function public.delete_account_by_email(
  p_email text,
  p_requested_at timestamptz,
  p_reason text default 'e-mail request'
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  select id into v_user_id
  from auth.users
  where lower(email) = lower(btrim(p_email));

  if v_user_id is null then
    raise exception 'delete_account_by_email: no account has this address' using errcode = 'P0002';
  end if;

  perform public.delete_account(v_user_id, p_reason, p_requested_at);
end;
$$;
