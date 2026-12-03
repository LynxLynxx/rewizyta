-- Extensions on top of what every Supabase project ships with. pgcrypto
-- (gen_random_bytes, hmac, digest) and uuid-ossp are preinstalled in the
-- `extensions` schema, so they are not declared here.

-- Runs the daily waitlist purge (waitlist/waitlist_cron.sql). Supabase installs
-- it into pg_catalog; its tables and functions live in the `cron` schema.
create extension if not exists pg_cron with schema pg_catalog;
