-- M5, slice 1: the synced tables, forced RLS and per-user encryption
-- (docs/BACKEND_SCHEMA.md, "Synced tables", "Row Level Security", "Personal
-- data, encryption and retention"). Generated from supabase/schemas/synced/ and
-- supabase/schemas/pii/ by `supabase db schema declarative sync`; two hand edits,
-- marked below: the column grants moved after the table-level revoke that would
-- otherwise wipe them, and the backfill at the end.
--
-- Expand only: new tables and functions, and a trigger on auth.users that gives
-- every new account a data key in Vault and a profile row.

SET local check_function_bodies = off;

CREATE TABLE "public"."appointments" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "client_id"         uuid                     NOT NULL,
  "starts_at"         timestamp with time zone NOT NULL,
  "duration_minutes"  integer                  NOT NULL DEFAULT 60,
  "status"            text                     NOT NULL DEFAULT 'planned'::text,
  "is_time_fixed"     boolean                  NOT NULL DEFAULT false,
  "route_position"    integer,
  "note"              bytea,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "appointments_duration_minutes_check" CHECK ((duration_minutes > 0)),
  CONSTRAINT "appointments_pkey" PRIMARY KEY (id),
  CONSTRAINT "appointments_status_check" CHECK ((status = ANY (ARRAY['planned'::text, 'done'::text, 'cancelled'::text, 'no_show'::text]))),
  CONSTRAINT "appointments_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."appointments"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."appointments"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."appointments" FROM "anon";

CREATE TABLE "public"."clients" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "name"              bytea                    NOT NULL,
  "phone"             bytea,
  "address_line"      bytea,
  "town"              bytea,
  "postal_code"       bytea,
  "lat"               bytea,
  "lng"               bytea,
  "note"              bytea,
  "contact_id"        bytea,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "clients_pkey" PRIMARY KEY (id),
  CONSTRAINT "clients_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."clients"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."clients"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."clients" FROM "anon";

CREATE TABLE "public"."devices" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "platform"          text                     NOT NULL,
  "push_token"        text,
  "push_provider"     text,
  "app_version"       text,
  "last_seen_at"      timestamp with time zone,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "devices_pkey" PRIMARY KEY (id),
  CONSTRAINT "devices_platform_check" CHECK ((platform = ANY (ARRAY['android'::text, 'ios'::text]))),
  CONSTRAINT "devices_push_provider_check" CHECK ((push_provider = ANY (ARRAY['fcm'::text, 'unifiedpush'::text])))
);

ALTER TABLE "public"."devices"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."devices"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."devices" FROM "anon";

CREATE TABLE "public"."equipment" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "client_id"         uuid                     NOT NULL,
  "service_type_id"   uuid                     NOT NULL,
  "label"             bytea,
  "count"             integer                  NOT NULL DEFAULT 1,
  "note"              bytea,
  "last_visit_at"     date,
  "next_due_at"       date,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "equipment_count_check" CHECK ((count > 0)),
  CONSTRAINT "equipment_pkey" PRIMARY KEY (id),
  CONSTRAINT "equipment_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."equipment"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."equipment"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."equipment" FROM "anon";

CREATE TABLE "public"."profiles" (
  "user_id"               uuid                     NOT NULL,
  "business_name"         text,
  "owner_name"            bytea,
  "phone"                 bytea,
  "sms_sender_name"       text,
  "sms_template"          text                     NOT NULL DEFAULT 'Dzień dobry {imie}, zbliża się termin: {usluga} – {termin}. Proszę o kontakt: {telefon}. {firma}'::text,
  "reminder_offsets_days" integer[]                NOT NULL DEFAULT '{30,7}'::integer[],
  "sms_balance"           integer                  NOT NULL DEFAULT 0,
  "timezone"              text                     NOT NULL DEFAULT 'Europe/Warsaw'::text,
  "home_lat"              bytea,
  "home_lng"              bytea,
  "work_start"            time without time zone   NOT NULL DEFAULT '08:00:00'::time WITHOUT time zone,
  "work_end"              time without time zone   NOT NULL DEFAULT '16:00:00'::time WITHOUT time zone,
  "slots_per_day"         integer                  NOT NULL DEFAULT 8,
  "slot_minutes"          integer                  NOT NULL DEFAULT 60,
  "travel_speed_kmh"      integer                  NOT NULL DEFAULT 40,
  "route_mode"            text                     NOT NULL DEFAULT 'nearest_neighbour'::text,
  "paid_until"            date,
  "created_at"            timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"            timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"            timestamp with time zone,
  "server_updated_at"     timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "profiles_pkey" PRIMARY KEY (user_id),
  CONSTRAINT "profiles_route_mode_check" CHECK ((route_mode = ANY (ARRAY['nearest_neighbour'::text, 'manual'::text]))),
  CONSTRAINT "profiles_slot_minutes_check" CHECK ((slot_minutes > 0)),
  CONSTRAINT "profiles_travel_speed_kmh_check" CHECK ((travel_speed_kmh > 0))
);

ALTER TABLE "public"."profiles"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."profiles"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."profiles" FROM "anon";

CREATE TABLE "public"."reminders" (
  "id"                  uuid                     NOT NULL,
  "user_id"             uuid                     NOT NULL,
  "client_id"           uuid                     NOT NULL,
  "kind"                text                     NOT NULL,
  "equipment_id"        uuid,
  "appointment_id"      uuid,
  "due_on"              date,
  "offset_days"         integer,
  "send_at"             timestamp with time zone NOT NULL,
  "phone"               bytea                    NOT NULL,
  "body"                bytea                    NOT NULL,
  "status"              text                     NOT NULL DEFAULT 'pending'::text,
  "provider_message_id" text,
  "sent_at"             timestamp with time zone,
  "error"               text,
  "created_at"          timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"          timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"          timestamp with time zone,
  "server_updated_at"   timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "reminders_kind_check" CHECK ((kind = ANY (ARRAY['due'::text, 'appointment'::text, 'manual'::text]))),
  CONSTRAINT "reminders_pkey" PRIMARY KEY (id),
  CONSTRAINT "reminders_status_check" CHECK ((status = ANY (ARRAY['pending'::text, 'sent'::text, 'delivered'::text, 'failed'::text, 'cancelled'::text])))
);

ALTER TABLE "public"."reminders"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."reminders"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."reminders" FROM "anon";

CREATE TABLE "public"."service_types" (
  "id"                   uuid                     NOT NULL,
  "user_id"              uuid                     NOT NULL,
  "trade_id"             uuid,
  "name"                 text,
  "cycle_months"         integer                  NOT NULL,
  "default_price_grosze" integer,
  "template_key"         text,
  "sort_order"           integer                  NOT NULL DEFAULT 0,
  "is_archived"          boolean                  NOT NULL DEFAULT false,
  "created_at"           timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"           timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"           timestamp with time zone,
  "server_updated_at"    timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "service_types_check" CHECK (((name IS NOT NULL) OR (template_key IS NOT NULL))),
  CONSTRAINT "service_types_cycle_months_check" CHECK ((cycle_months > 0)),
  CONSTRAINT "service_types_pkey" PRIMARY KEY (id),
  CONSTRAINT "service_types_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."service_types"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."service_types"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."service_types" FROM "anon";

CREATE TABLE "public"."trades" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "name"              text,
  "template_key"      text,
  "sort_order"        integer                  NOT NULL DEFAULT 0,
  "is_archived"       boolean                  NOT NULL DEFAULT false,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "trades_check" CHECK (((name IS NOT NULL) OR (template_key IS NOT NULL))),
  CONSTRAINT "trades_pkey" PRIMARY KEY (id),
  CONSTRAINT "trades_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."trades"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."trades"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."trades" FROM "anon";

CREATE TABLE "public"."visit_items" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "visit_id"          uuid                     NOT NULL,
  "equipment_id"      uuid                     NOT NULL,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "visit_items_pkey" PRIMARY KEY (id),
  CONSTRAINT "visit_items_visit_id_equipment_id_key" UNIQUE (visit_id, equipment_id)
);

ALTER TABLE "public"."visit_items"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."visit_items"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."visit_items" FROM "anon";

CREATE TABLE "public"."visits" (
  "id"                uuid                     NOT NULL,
  "user_id"           uuid                     NOT NULL,
  "client_id"         uuid                     NOT NULL,
  "done_at"           date                     NOT NULL,
  "price_grosze"      integer,
  "note"              bytea,
  "appointment_id"    uuid,
  "created_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "updated_at"        timestamp with time zone NOT NULL DEFAULT now(),
  "deleted_at"        timestamp with time zone,
  "server_updated_at" timestamp with time zone NOT NULL DEFAULT now(),
  CONSTRAINT "visits_pkey" PRIMARY KEY (id),
  CONSTRAINT "visits_user_id_id_key" UNIQUE (user_id, id)
);

ALTER TABLE "public"."visits"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."visits"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."visits" FROM "anon";

CREATE OR REPLACE FUNCTION public.handle_new_user()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
begin
  perform vault.create_secret(
    encode(extensions.gen_random_bytes(32), 'base64'),
    'pii_key:' || new.id
  );
  insert into public.profiles (user_id) values (new.id);
  return new;
end;
$function$;

REVOKE ALL ON FUNCTION "public"."handle_new_user"() FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.pii_decrypt (
  p_cipher bytea
)
  RETURNS text
  LANGUAGE sql
  STABLE
  STRICT
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
  select extensions.pgp_sym_decrypt(p_cipher, public.pii_key());
$function$;

REVOKE ALL ON FUNCTION "public"."pii_decrypt"(bytea) FROM PUBLIC, "anon", "service_role";

CREATE OR REPLACE FUNCTION public.pii_encrypt (
  p_plain text
)
  RETURNS bytea
  LANGUAGE sql
  STRICT
  SECURITY DEFINER
  SET search_path TO ''
  AS $function$
  select extensions.pgp_sym_encrypt(p_plain, public.pii_key(), 'cipher-algo=aes256, s2k-mode=1');
$function$;

REVOKE ALL ON FUNCTION "public"."pii_encrypt"(text) FROM PUBLIC, "anon", "service_role";

CREATE OR REPLACE FUNCTION public.pii_key()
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
  where name = 'pii_key:' || (select auth.uid());

  if v_key is null then
    raise exception 'pii: no data key for this session' using errcode = '28000';
  end if;
  return v_key;
end;
$function$;

REVOKE ALL ON FUNCTION "public"."pii_key"() FROM PUBLIC, "anon", "authenticated", "service_role";

CREATE OR REPLACE FUNCTION public.reminders_check_phone_write()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
begin
  if current_user <> 'authenticated' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- An upsert of a row that exists goes on to the update, which the rule
    -- below judges; BEFORE INSERT fires before the conflict is known.
    if exists (select 1 from public.reminders where id = new.id) then
      return new;
    end if;
    if new.kind <> 'manual' or new.status not in ('pending', 'cancelled') then
      raise exception 'reminders: the phone creates only manual reminders, pending or cancelled'
        using errcode = '42501';
    end if;
  elsif old.status <> 'pending'
    or new.status not in ('pending', 'cancelled')
    or new.kind <> old.kind then
    raise exception 'reminders: the phone changes only a pending reminder, and only to pending or cancelled'
      using errcode = '42501';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.set_server_updated_at()
  RETURNS TRIGGER
  LANGUAGE plpgsql
  SET search_path TO ''
  AS $function$
begin
  new.server_updated_at := now();
  return new;
end;
$function$;

ALTER TABLE "public"."appointments"
  ADD CONSTRAINT "appointments_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."clients"
  ADD CONSTRAINT "clients_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."appointments"
  ADD CONSTRAINT "appointments_user_id_client_id_fkey" FOREIGN KEY (user_id, client_id) REFERENCES public.clients(user_id, id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."devices"
  ADD CONSTRAINT "devices_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."equipment"
  ADD CONSTRAINT "equipment_user_id_client_id_fkey" FOREIGN KEY (user_id, client_id) REFERENCES public.clients(user_id, id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."equipment"
  ADD CONSTRAINT "equipment_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."profiles"
  ADD CONSTRAINT "profiles_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."reminders"
  ADD CONSTRAINT "reminders_user_id_appointment_id_fkey" FOREIGN KEY (user_id, appointment_id) REFERENCES public.appointments(user_id, id) ON DELETE SET NULL (appointment_id)
    DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."reminders"
  ADD CONSTRAINT "reminders_user_id_client_id_fkey" FOREIGN KEY (user_id, client_id) REFERENCES public.clients(user_id, id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."reminders"
  ADD CONSTRAINT "reminders_user_id_equipment_id_fkey" FOREIGN KEY (user_id, equipment_id) REFERENCES public.equipment(user_id, id) ON DELETE SET NULL (equipment_id) DEFERRABLE
    INITIALLY DEFERRED;

ALTER TABLE "public"."reminders"
  ADD CONSTRAINT "reminders_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."service_types"
  ADD CONSTRAINT "service_types_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."equipment"
  ADD CONSTRAINT "equipment_user_id_service_type_id_fkey" FOREIGN KEY (user_id, service_type_id) REFERENCES public.service_types(user_id, id) DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."trades"
  ADD CONSTRAINT "trades_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."service_types"
  ADD CONSTRAINT "service_types_user_id_trade_id_fkey" FOREIGN KEY (user_id, trade_id) REFERENCES public.trades(user_id, id) ON DELETE SET NULL (trade_id) DEFERRABLE
    INITIALLY DEFERRED;

ALTER TABLE "public"."visit_items"
  ADD CONSTRAINT "visit_items_user_id_equipment_id_fkey" FOREIGN KEY (user_id, equipment_id) REFERENCES public.equipment(user_id, id) ON DELETE CASCADE DEFERRABLE
    INITIALLY DEFERRED;

ALTER TABLE "public"."visit_items"
  ADD CONSTRAINT "visit_items_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."visits"
  ADD CONSTRAINT "visits_user_id_appointment_id_fkey" FOREIGN KEY (user_id, appointment_id) REFERENCES public.appointments(user_id, id) ON DELETE SET NULL (appointment_id)
    DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."visits"
  ADD CONSTRAINT "visits_user_id_client_id_fkey" FOREIGN KEY (user_id, client_id) REFERENCES public.clients(user_id, id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED;

ALTER TABLE "public"."visits"
  ADD CONSTRAINT "visits_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."visit_items"
  ADD CONSTRAINT "visit_items_user_id_visit_id_fkey" FOREIGN KEY (user_id, visit_id) REFERENCES public.visits(user_id, id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED;

CREATE INDEX appointments_user_id_server_updated_at_idx ON public.appointments USING btree (user_id, server_updated_at);

CREATE INDEX appointments_user_id_starts_at_idx ON public.appointments USING btree (user_id, starts_at);

CREATE INDEX clients_user_id_server_updated_at_idx ON public.clients USING btree (user_id, server_updated_at);

CREATE INDEX devices_user_id_server_updated_at_idx ON public.devices USING btree (user_id, server_updated_at);

CREATE INDEX equipment_client_id_idx ON public.equipment USING btree (client_id);

CREATE INDEX equipment_user_id_next_due_at_idx ON public.equipment USING btree (user_id, next_due_at);

CREATE INDEX equipment_user_id_server_updated_at_idx ON public.equipment USING btree (user_id, server_updated_at);

CREATE UNIQUE INDEX reminders_due_idx ON public.reminders USING btree (equipment_id, due_on, offset_days)
  WHERE (kind = 'due'::text);

CREATE INDEX reminders_user_id_server_updated_at_idx ON public.reminders USING btree (user_id, server_updated_at);

CREATE INDEX reminders_user_id_status_send_at_idx ON public.reminders USING btree (user_id, status, send_at);

CREATE INDEX service_types_user_id_server_updated_at_idx ON public.service_types USING btree (user_id, server_updated_at);

CREATE UNIQUE INDEX service_types_user_id_template_key_idx ON public.service_types USING btree (user_id, template_key)
  WHERE (template_key IS NOT NULL);

CREATE INDEX trades_user_id_server_updated_at_idx ON public.trades USING btree (user_id, server_updated_at);

CREATE UNIQUE INDEX trades_user_id_template_key_idx ON public.trades USING btree (user_id, template_key)
  WHERE (template_key IS NOT NULL);

CREATE INDEX visit_items_user_id_server_updated_at_idx ON public.visit_items USING btree (user_id, server_updated_at);

CREATE INDEX visits_client_id_done_at_idx ON public.visits USING btree (client_id, done_at DESC);

CREATE INDEX visits_user_id_server_updated_at_idx ON public.visits USING btree (user_id, server_updated_at);

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.appointments
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.clients
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.devices
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.equipment
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER reminders_check_phone_write
  BEFORE INSERT OR UPDATE ON public.reminders
  FOR EACH ROW
  EXECUTE FUNCTION public.reminders_check_phone_write();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.reminders
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.service_types
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.trades
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.visit_items
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE TRIGGER set_server_updated_at
  BEFORE INSERT OR UPDATE ON public.visits
  FOR EACH ROW
  EXECUTE FUNCTION public.set_server_updated_at();

CREATE POLICY "appointments: own rows" ON "public"."appointments"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "clients: own rows" ON "public"."clients"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "devices: own rows" ON "public"."devices"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "equipment: own rows" ON "public"."equipment"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "profiles: own rows" ON "public"."profiles"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "reminders: own rows" ON "public"."reminders"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "service_types: own rows" ON "public"."service_types"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "trades: own rows" ON "public"."trades"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "visit_items: own rows" ON "public"."visit_items"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

CREATE POLICY "visits: own rows" ON "public"."visits"
  FOR ALL
  TO "authenticated"
  USING ((user_id = ( SELECT auth.uid() AS uid)))
  WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

GRANT EXECUTE ON FUNCTION "public"."handle_new_user"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."pii_decrypt"(bytea) TO "authenticated", "postgres";

GRANT EXECUTE ON FUNCTION "public"."pii_encrypt"(text) TO "authenticated", "postgres";

GRANT EXECUTE ON FUNCTION "public"."pii_key"() TO "postgres";

GRANT EXECUTE ON FUNCTION "public"."reminders_check_phone_write"() TO PUBLIC, "anon", "authenticated", "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."set_server_updated_at"() TO PUBLIC, "anon", "authenticated", "postgres", "service_role";

REVOKE ALL ON TABLE "public"."appointments" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."appointments" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."appointments" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."clients" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."clients" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."clients" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."devices" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."devices" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."devices" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."equipment" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."equipment" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."equipment" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."profiles" FROM "authenticated";

GRANT SELECT ON TABLE "public"."profiles" TO "authenticated";

-- Hand-moved: column grants after the table-level revoke, which would wipe them.
GRANT UPDATE (
  business_name, owner_name, phone, sms_template, reminder_offsets_days, timezone,
  home_lat, home_lng, work_start, work_end, slots_per_day, slot_minutes, travel_speed_kmh,
  route_mode, updated_at
) ON TABLE "public"."profiles" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."profiles" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."reminders" FROM "authenticated";

GRANT SELECT ON TABLE "public"."reminders" TO "authenticated";

-- Hand-moved, as for profiles.
GRANT INSERT (
  id, user_id, client_id, kind, equipment_id, appointment_id, due_on, offset_days, send_at,
  phone, body, status, created_at, updated_at, deleted_at
), UPDATE (
  id, user_id, client_id, kind, equipment_id, appointment_id, due_on, offset_days, send_at,
  phone, body, status, created_at, updated_at, deleted_at
) ON TABLE "public"."reminders" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."reminders" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."service_types" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."service_types" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."service_types" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."trades" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."trades" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."trades" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."visit_items" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."visit_items" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."visit_items" TO "postgres", "service_role";

REVOKE ALL ON TABLE "public"."visits" FROM "authenticated";

GRANT INSERT, SELECT, UPDATE ON TABLE "public"."visits" TO "authenticated";

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."visits" TO "postgres", "service_role";

-- ---------------------------------------------------------------------------
-- Hand-written data: accounts created before this migration get their data key
-- and profile, as the sign-up trigger would have given them.
-- ---------------------------------------------------------------------------

select vault.create_secret(encode(extensions.gen_random_bytes(32), 'base64'), 'pii_key:' || u.id)
from auth.users u
where not exists (select 1 from vault.secrets s where s.name = 'pii_key:' || u.id);

insert into public.profiles (user_id)
select id from auth.users
on conflict (user_id) do nothing;
