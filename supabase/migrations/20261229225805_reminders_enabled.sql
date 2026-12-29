ALTER TABLE "public"."profiles"
  ADD COLUMN "reminders_enabled" boolean NOT NULL DEFAULT true;

GRANT UPDATE ("reminders_enabled") ON TABLE "public"."profiles" TO "authenticated";
