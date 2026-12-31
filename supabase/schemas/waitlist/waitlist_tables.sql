-- The pre-launch waitlist: the mailing list, its promo codes, the record of
-- purged opt-outs and a small rate limiter for the public edge functions
-- (docs/BACKEND_SCHEMA.md, "Remote-only tables").
--
-- Nobody but the service role touches these tables: RLS is enabled and forced
-- with no policy, and the API roles lose every grant (waitlist_security.sql).
-- The launch date is the exception: the service role only reads it.
-- The waitlist-* edge functions call the service-role-only functions in
-- waitlist_functions.sql, which keep each step (sign-up, confirmation,
-- unsubscribe) to one atomic statement.

-- ---------------------------------------------------------------------------
-- waitlist_signups
-- ---------------------------------------------------------------------------

create table public.waitlist_signups (
  id uuid primary key default gen_random_uuid(),
  -- Stored lower-cased, so the plain unique constraint is case-insensitive.
  email text not null unique
    check (email = lower(email) and length(email) between 3 and 254 and position('@' in email) > 1),
  trade text check (trade in ('chimney', 'gas', 'boiler', 'other')),
  source text check (length(source) <= 200),
  -- 256-bit random, base64url. Cleared on confirmation.
  confirm_token text unique,
  -- When the last confirmation or code-reminder mail went out. Throttles repeat sign-ups.
  signup_mailed_at timestamptz,
  confirmed_at timestamptz,
  -- 256-bit random, base64url. Lives as long as the row; every mail links to it.
  unsubscribe_token text not null unique,
  unsubscribed_at timestamptz,
  last_mailed_at timestamptz,
  promo_code text not null unique,
  -- The page promises "3 miesiące za darmo", so every code it hands out is
  -- worth a 90-day trial. A later campaign with another reward changes the
  -- default in its own migration.
  promo_reward text default 'trial_90d' check (promo_reward in ('sms_100', 'trial_90d')),
  redeemed_at timestamptz,
  redeemed_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  -- Survey answers as the waitlist-signup function validated them (see
  -- functions/_shared/waitlist/survey.ts): option keys, never free-form labels,
  -- plus a short text for "other".
  answers jsonb
    check (jsonb_typeof(answers) = 'object' and length(answers::text) <= 4000),
  -- E.164. Given only for a call-back, and only with consent.
  phone text
    check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  -- When the visitor last ticked "contact me about Rewizyta" on the page. The
  -- double opt-in (confirmed_at) is still what allows a second mail.
  consented_at timestamptz,
  -- A phone number is kept only under that consent.
  constraint waitlist_signups_phone_needs_consent check (phone is null or consented_at is not null)
);

comment on table public.waitlist_signups is
  'Pre-launch mailing list. Service role only (RLS forced, no policy). See docs/DATABASE.md.';

-- ---------------------------------------------------------------------------
-- promo_redemptions
-- ---------------------------------------------------------------------------

-- One row per account that used a promo code; the primary key keeps it to one
-- code. Written by redeem_promo(), gone with the account.
create table public.promo_redemptions (
  user_id uuid primary key references auth.users (id) on delete cascade,
  redeemed_at timestamptz not null default now()
);

comment on table public.promo_redemptions is
  'One row per account that used a promo code. Service role only (RLS forced, no policy).';

-- ---------------------------------------------------------------------------
-- rate_limits: fixed-window counters for public endpoints
-- ---------------------------------------------------------------------------

create table public.rate_limits (
  -- '<endpoint>:<hmac of the client ip>', never the address itself, or
  -- 'redeem_promo:<user id>'.
  key text not null,
  window_start timestamptz not null,
  hits integer not null default 1,
  primary key (key, window_start)
);

comment on table public.rate_limits is
  'Hit counters keyed by a keyed hash of the caller, or its account id. Rows older than a day are deleted on the next hit.';

-- ---------------------------------------------------------------------------
-- waitlist_launch
-- ---------------------------------------------------------------------------

-- At most one row: the day the app was launched, a date in Europe/Warsaw. No
-- row: not launched yet. The owner sets it by hand (supabase/README.md, "The
-- launch date"). The check is there because a mistyped year would delete the
-- whole list the next night.
create table public.waitlist_launch (
  id boolean primary key default true check (id),
  launched_on date not null constraint waitlist_launch_not_too_early check (launched_on >= date '2027-01-01')
);

comment on table public.waitlist_launch is
  'At most one row: the launch date. The list is deleted 12 months after it. RLS forced, no policy; the service role reads.';

-- ---------------------------------------------------------------------------
-- The opt-out record (retention: an unsubscribed row is deleted 30 days after
-- the opt-out, and every row 12 months after the launch; only a keyed hash of
-- an unsubscribed address stays)
-- ---------------------------------------------------------------------------

-- One row: the HMAC key, drawn once per project. Without it a hash of a known
-- address could be recomputed by anyone who sees the opt-out table.
create table public.waitlist_opt_out_key (
  id boolean primary key default true check (id),
  key bytea not null default extensions.gen_random_bytes(32)
);

comment on table public.waitlist_opt_out_key is
  'One row: the key for waitlist_email_hash(). Service role only (RLS forced, no policy).';

-- The one row, and with it the key, is data, not schema, so it is not declared
-- here (declarative files must not hold data). The migration that creates the
-- table inserts it:
--   insert into public.waitlist_opt_out_key default values;

-- Addresses whose unsubscribed row was purged. Never the address itself.
create table public.waitlist_opt_outs (
  email_hash bytea primary key,
  created_at timestamptz not null default now()
);

comment on table public.waitlist_opt_outs is
  'HMAC of every purged unsubscribed address, so the opt-out holds. Service role only (RLS forced, no policy).';
