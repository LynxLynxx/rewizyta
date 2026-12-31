SET local check_function_bodies = off;

DROP FUNCTION "public"."delete_account"(uuid, text, timestamp WITH time zone);

CREATE OR REPLACE FUNCTION public.delete_account (
  p_user_id      uuid,
  p_reason       text                     DEFAULT NULL::text,
  p_requested_at timestamp with time zone DEFAULT now()
)
  RETURNS text
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."delete_account"(uuid, text, timestamp WITH time zone) FROM PUBLIC, "anon", "authenticated";

GRANT EXECUTE ON FUNCTION "public"."delete_account"(uuid, text, timestamp WITH time zone) TO "postgres", "service_role";
