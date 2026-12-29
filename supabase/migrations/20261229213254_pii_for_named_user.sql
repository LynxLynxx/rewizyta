SET local check_function_bodies = off;

CREATE OR REPLACE FUNCTION public.pii_decrypt_for (
  p_user_id uuid,
  p_cipher  bytea
)
  RETURNS text
  LANGUAGE plpgsql
  STABLE
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_key text := public.pii_key_for(p_user_id);
begin
  return extensions.pgp_sym_decrypt(p_cipher, v_key);
end;
$function$;

REVOKE ALL ON FUNCTION "public"."pii_decrypt_for"(uuid, bytea) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.pii_encrypt_for (
  p_user_id uuid,
  p_plain   text
)
  RETURNS bytea
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
declare
  v_key text := public.pii_key_for(p_user_id);
begin
  return extensions.pgp_sym_encrypt(p_plain, v_key, 'cipher-algo=aes256, s2k-mode=1');
end;
$function$;

REVOKE ALL ON FUNCTION "public"."pii_encrypt_for"(uuid, text) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.pii_key_for (
  p_user_id uuid
)
  RETURNS text
  LANGUAGE plpgsql
  STABLE
  SET search_path TO ''
  AS $function$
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
$function$;

REVOKE ALL ON FUNCTION "public"."pii_key_for"(uuid) FROM PUBLIC, "anon", "authenticated", "service_role";

GRANT EXECUTE ON FUNCTION "public"."pii_decrypt_for"(uuid, bytea) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."pii_encrypt_for"(uuid, text) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."pii_key_for"(uuid) TO "postgres";
