SET local check_function_bodies = off;

CREATE TABLE "public"."account_deletions" (
  "user_id_hash" text                     NOT NULL,
  "requested_at" timestamp with time zone NOT NULL,
  "completed_at" timestamp with time zone NOT NULL,
  "reason"       text,
  CONSTRAINT "account_deletions_pkey" PRIMARY KEY (user_id_hash),
  CONSTRAINT "account_deletions_reason_check" CHECK ((length(reason) <= 200))
);

ALTER TABLE "public"."account_deletions"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."account_deletions"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."account_deletions" FROM "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.delete_account (
  p_user_id      uuid,
  p_reason       text                     DEFAULT NULL::text,
  p_requested_at timestamp with time zone DEFAULT now()
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."delete_account"(uuid, text, timestamp WITH time zone) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.delete_account_by_email (
  p_email        text,
  p_requested_at timestamp with time zone,
  p_reason       text                     DEFAULT 'e-mail request'::text
)
  RETURNS void
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."delete_account_by_email"(text, timestamp WITH time zone, text) FROM PUBLIC, "anon", "authenticated";

GRANT EXECUTE ON FUNCTION "public"."delete_account"(uuid, text, timestamp WITH time zone) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."delete_account_by_email"(text, timestamp WITH time zone, text) TO "postgres", "service_role";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."account_deletions" TO "postgres", "service_role";
