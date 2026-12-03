-- Deletes an account's data in one transaction (docs/TRD.md, "Account export
-- and deletion"): every pending reminder is cancelled, every row of the user's
-- in the synced tables is hard-deleted (the one physical delete besides the
-- 30-day purge), the user's Vault key is dropped, which crypto-shreds the
-- ciphertext left in backups, and the deletion is recorded by the id's hash.
--
-- It leaves the auth user: the delete-account edge function removes it next,
-- with auth.admin.deleteUser. Safe to run again, so a retry after a failed
-- auth delete finishes the job; the first account_deletions row stays. A row a
-- second phone pushes in between (one without personal data, since there is
-- no key to encrypt with) goes with the auth user's on-delete cascade.
--
-- Security definer: Vault and the hard delete need the owner. Only the service
-- role may call it (account_security.sql); it trusts p_user_id, which the edge
-- function takes from the caller's verified token.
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
begin
  if p_user_id is null then
    raise exception 'delete_account: no user id' using errcode = '22004';
  end if;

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
-- operator runs after the address confirmed it. Unlike the app's path it also
-- removes the auth user, in the same transaction, so it is one command (the
-- runbook is in supabase/README.md). Raises P0002 when no account has the
-- address.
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
  delete from auth.users where id = v_user_id;
end;
$$;
