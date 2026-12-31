SET local check_function_bodies = off;

CREATE TABLE "public"."waitlist_launch" (
  "id"          boolean NOT NULL DEFAULT true,
  "launched_on" date    NOT NULL,
  CONSTRAINT "waitlist_launch_id_check" CHECK (id),
  CONSTRAINT "waitlist_launch_not_too_early" CHECK ((launched_on >= '2027-01-01'::date)),
  CONSTRAINT "waitlist_launch_pkey" PRIMARY KEY (id)
);

ALTER TABLE "public"."waitlist_launch"
  ENABLE ROW LEVEL SECURITY;

ALTER TABLE "public"."waitlist_launch"
  FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE "public"."waitlist_launch" FROM "anon", "authenticated";

CREATE OR REPLACE FUNCTION public.waitlist_purge()
  RETURNS void
  LANGUAGE sql
  SET search_path TO ''
  AS $function$
  with purged as (
    delete from public.waitlist_signups
    where unsubscribed_at <= now() - interval '30 days'
      or exists (
        select 1 from public.waitlist_launch
        where (now() at time zone 'Europe/Warsaw')::date >= (launched_on + interval '12 months')::date
      )
    returning email, unsubscribed_at
  )
  insert into public.waitlist_opt_outs (email_hash)
  select public.waitlist_email_hash(email) from purged where unsubscribed_at is not null
  on conflict (email_hash) do nothing;

  delete from public.rate_limits where window_start < now() - interval '1 day';
$function$;

COMMENT ON TABLE "public"."waitlist_launch" IS 'At most one row: the launch date. The list is deleted 12 months after it. RLS forced, no policy; the service role reads.';

GRANT DELETE, INSERT, MAINTAIN, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE ON TABLE "public"."waitlist_launch" TO "postgres";

REVOKE ALL ON TABLE "public"."waitlist_launch" FROM "service_role";

GRANT SELECT ON TABLE "public"."waitlist_launch" TO "service_role";
