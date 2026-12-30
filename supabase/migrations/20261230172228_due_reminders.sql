SET local check_function_bodies = off;

DROP INDEX "public"."reminders_due_idx";

CREATE OR REPLACE FUNCTION public.create_due_reminders (
  p_user_id   uuid,
  p_reminders jsonb
)
  RETURNS integer
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  with inserted as (
    insert into public.reminders (id, user_id, client_id, kind, equipment_id, due_on, offset_days,
      send_at, phone, body, status)
    select gen_random_uuid(), p_user_id, n.client_id, 'due', n.equipment_id, n.due_on, n.offset_days,
      n.send_at, public.pii_encrypt_for(p_user_id, n.phone), public.pii_encrypt_for(p_user_id, n.body),
      'pending'
    from jsonb_to_recordset(p_reminders) as n(client_id uuid, due_on date, offset_days integer,
      send_at timestamptz, equipment_id uuid, phone text, body text)
    -- A null in the guard's columns would not collide.
    where n.due_on is not null and n.offset_days is not null
      and exists (select 1 from public.clients c where c.user_id = p_user_id and c.id = n.client_id)
      and (n.equipment_id is null or exists (
        select 1 from public.equipment e
        where e.user_id = p_user_id and e.id = n.equipment_id and e.client_id = n.client_id
      ))
    on conflict (client_id, due_on, offset_days) where kind = 'due' do nothing
    returning 1
  )
  select count(*)::integer from inserted;
$function$;

REVOKE ALL ON FUNCTION "public"."create_due_reminders"(uuid, jsonb) FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.due_reminder_accounts()
  RETURNS uuid[]
  LANGUAGE sql
  STABLE
  SET search_path TO ''
  AS $function$
  select coalesce(array_agg(p.user_id order by p.user_id), '{}')
  from public.profiles p
  where p.reminders_enabled and p.business_name ~ '\S' and p.phone is not null;
$function$;

REVOKE ALL ON FUNCTION "public"."due_reminder_accounts"() FROM PUBLIC, "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.due_reminders_to_create (
  p_user_id uuid,
  p_now     timestamp with time zone
)
  RETURNS jsonb
  LANGUAGE sql
  STABLE
  SET search_path TO ''
  AS $function$
  with account as (
    select p.user_id, p.business_name, public.pii_decrypt_for(p.user_id, p.phone) as business_phone,
      p.sms_template, p.reminder_offsets_days, p.timezone, (p_now at time zone p.timezone)::date as today
    from public.profiles p
    where p.user_id = p_user_id and p.reminders_enabled and p.business_name ~ '\S'
  ),
  due as (
    select e.client_id, e.next_due_at as due_on, e.next_due_at - a.today as offset_days,
      -- 08:00 of the local day; the booking cut-off is its local midnight.
      (a.today + time '08:00') at time zone a.timezone as send_at,
      a.today::timestamp at time zone a.timezone as day_start,
      case when count(*) = 1 then (array_agg(e.id))[1] end as equipment_id,
      jsonb_agg(jsonb_build_object('name', s.name, 'template_key', s.template_key)
        order by s.sort_order, s.id) as services
    from account a
    join public.equipment e on e.user_id = a.user_id and e.deleted_at is null
      and e.next_due_at - a.today = any (a.reminder_offsets_days)
    join public.service_types s on s.user_id = e.user_id and s.id = e.service_type_id
    group by e.client_id, e.next_due_at, a.today, a.timezone
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'client_id', d.client_id,
      'due_on', d.due_on,
      'offset_days', d.offset_days,
      'send_at', d.send_at,
      'equipment_id', d.equipment_id,
      'template', a.sms_template,
      'client_name', public.pii_decrypt_for(p_user_id, c.name),
      'client_phone', public.pii_decrypt_for(p_user_id, c.phone),
      'business_name', a.business_name,
      'business_phone', a.business_phone,
      'services', d.services
    ) order by d.client_id, d.due_on), '[]')
  from due d
  cross join account a
  join public.clients c on c.user_id = p_user_id and c.id = d.client_id and c.deleted_at is null
  where a.business_phone ~ '\S'
    and public.pii_decrypt_for(p_user_id, c.phone) ~ '\S'
    -- An open booking, as the app counts one (AppointmentsService).
    and not exists (
      select 1 from public.appointments b
      where b.user_id = p_user_id and b.client_id = d.client_id and b.status = 'planned'
        and b.deleted_at is null and b.starts_at >= d.day_start
    )
    -- Cancelled and soft-deleted reminders still hold their place.
    and not exists (
      select 1 from public.reminders r
      where r.user_id = p_user_id and r.client_id = d.client_id and r.kind = 'due'
        and r.due_on = d.due_on and r.offset_days = d.offset_days
    );
$function$;

REVOKE ALL ON FUNCTION "public"."due_reminders_to_create"(uuid, timestamp WITH time zone) FROM PUBLIC, "anon", "authenticated";

CREATE UNIQUE INDEX reminders_due_idx ON public.reminders USING btree (client_id, due_on, offset_days)
  WHERE (kind = 'due'::text);

GRANT EXECUTE ON FUNCTION "public"."create_due_reminders"(uuid, jsonb) TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."due_reminder_accounts"() TO "postgres", "service_role";

GRANT EXECUTE ON FUNCTION "public"."due_reminders_to_create"(uuid, timestamp WITH time zone) TO "postgres", "service_role";
