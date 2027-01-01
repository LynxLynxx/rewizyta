-- Deletes an account in one transaction (docs/TRD.md, "Account export and
-- deletion"):
--   1. every pending reminder is cancelled;
--   2. the user's Vault key is dropped (a backup from before still holds the
--      key and the ciphertext, so the data is gone from backups only once
--      they roll off);
--   3. the auth user is deleted, which ends every session and, by cascade,
--      hard-deletes every row of the user's in the synced tables (the one
--      physical delete besides the 30-day purge);
--   4. the user's entries in Supabase Auth's audit log and its sign-in records
--      (auth.flow_state) are deleted;
--   5. the deletion is recorded by the hash of the id.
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
--
-- Returns the account's address when this call deleted the account, otherwise
-- null (also for an account without an address).
create function public.delete_account(
  p_user_id uuid,
  p_reason text default null,
  p_requested_at timestamptz default now()
)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_deleted_email text;
begin
  if p_user_id is null then
    raise exception 'delete_account: no user id' using errcode = '22004';
  end if;

  select email into v_email from auth.users where id = p_user_id;

  -- Nothing goes out for an account that is gone. An M6 sender holding one of
  -- these rows is waited for.
  update public.reminders set status = 'cancelled'
  where user_id = p_user_id and status = 'pending';

  delete from vault.secrets where name = 'pii_key:' || p_user_id;

  -- Every user_id references auth.users on delete cascade, so this also
  -- hard-deletes the user's rows in every synced table, and GoTrue's sessions
  -- and refresh tokens. Before the audit purge: GoTrue writes an entry in a
  -- transaction that touches these rows (a login, a refresh), so one already
  -- running makes this wait and is committed by the time the purge reads, and
  -- one that starts later fails on the deleted rows.
  -- The returned address comes from this delete and not from the read above:
  -- of two calls at the same time, only the one that deleted the row gets it.
  delete from auth.users where id = p_user_id returning email into v_deleted_email;

  -- The audit log names a user by id and by address: actor_id and
  -- actor_username on the user's own events (sign-up, login, token refresh,
  -- password change, logout), traits.user_id and traits.user_email on the
  -- admin API's. An entry goes when any string in its payload, at any depth,
  -- is the id or the address in any case, so a key GoTrue adds later is
  -- covered too; an empty address matches nothing. It scans the whole table,
  -- which has no index on the payload. The nightly purge_deleted() keeps the
  -- table to 30 days and catches an entry written without touching the user's
  -- rows.
  delete from auth.audit_log_entries e
  where exists (
    select 1 from jsonb_path_query(e.payload::jsonb, 'strict $.**') v
    where jsonb_typeof(v) = 'string'
      and lower(v #>> '{}') in (p_user_id::text, nullif(lower(v_email), ''))
  );

  -- No foreign key ties these to the user. After the auth.users delete for the
  -- same reason as the audit log.
  -- linking_target_id is read through jsonb: not every version of Auth has it.
  delete from auth.flow_state f
  where f.user_id = p_user_id or to_jsonb(f) ->> 'linking_target_id' = p_user_id::text;

  insert into public.account_deletions (user_id_hash, requested_at, completed_at, reason)
  values (
    pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(p_user_id::text, 'UTF8')), 'hex'),
    p_requested_at,
    pg_catalog.clock_timestamp(),
    p_reason
  )
  on conflict (user_id_hash) do nothing;

  return nullif(v_deleted_email, '');
end;
$$;

-- The same deletion for a request by e-mail (`/usun-konto/`), which the
-- operator runs after the address confirmed it: one command (the runbook is in
-- supabase/README.md). Raises P0002 when no account has the address.
create function public.delete_account_by_email(
  p_email text,
  p_requested_at timestamptz,
  p_reason text default 'email_request'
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
