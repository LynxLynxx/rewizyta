-- The technician's data, synced with the phone (docs/BACKEND_SCHEMA.md,
-- "Synced tables"). The drift tables in
-- packages/rewizyta_repositories/lib/src/database/tables/ are the wire format:
-- same column names, nullability, defaults and enum values.
--
-- Every table carries id (profiles: user_id), user_id, created_at, updated_at,
-- deleted_at and server_updated_at, which set_server_updated_at() stamps on
-- every write. Deletes are soft; the 30-day purge and account deletion are the
-- only physical deletes, and the foreign-key actions below serve them.
--
-- Foreign keys between synced tables include user_id, so a row can only point
-- at a parent of the same account (an FK check bypasses RLS). They are checked
-- at commit, so rows can be written in any order (sync_push checks them per row,
-- parents first, so one orphan cannot fail its call). An optional link is cleared
-- with `set null (<column>)`, never user_id.
--
-- Personal-data columns are bytea: pii_encrypt() ciphertext under the user's
-- own key (pii/). lat/lng are encrypted as text.

-- ---------------------------------------------------------------------------
-- profiles: one row per account, created by the sign-up trigger (pii/)
-- ---------------------------------------------------------------------------

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  -- {firma} in an SMS.
  business_name text,
  owner_name bytea,
  -- {telefon} in an SMS.
  phone bytea,
  -- Registered alphanumeric sender; null until approved. Server-written.
  sms_sender_name text,
  sms_template text not null
    default 'Dzień dobry {imie}, zbliża się termin: {usluga} – {termin}. Proszę o kontakt: {telefon}. {firma}',
  -- Days before the due date, sorted descending: at most 5, each from 0 to 365
  -- (the app's Profile.maxOffsetDays).
  reminder_offsets_days integer[] not null default '{30,7}'
    check (
      cardinality(reminder_offsets_days) <= 5
      and 0 <= all (reminder_offsets_days) and 365 >= all (reminder_offsets_days)
      -- A null passes the line above.
      and array_position(reminder_offsets_days, null) is null
    ),
  -- When false, the daily job creates no due reminders for this account.
  reminders_enabled boolean not null default true,
  -- Top-up messages left. Server-written.
  sms_balance integer not null default 0,
  -- Stored for the phone; the server works in Europe/Warsaw for every account.
  timezone text not null default 'Europe/Warsaw',
  -- Where the day starts and ends (usually the technician's home, so encrypted
  -- as text like clients.lat/lng); null = the first stop.
  home_lat bytea,
  home_lng bytea,
  work_start time not null default '08:00',
  work_end time not null default '16:00',
  slots_per_day integer not null default 8,
  slot_minutes integer not null default 60 check (slot_minutes > 0),
  travel_speed_kmh integer not null default 40 check (travel_speed_kmh > 0),
  route_mode text not null default 'nearest_neighbour'
    check (route_mode in ('nearest_neighbour', 'manual')),
  -- The last day whose reminders are sent (claim_due_sms). Starts 30 days
  -- after sign-up. Server-written.
  paid_until date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- clients
-- ---------------------------------------------------------------------------

create table public.clients (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name bytea not null,
  phone bytea,
  address_line bytea,
  town bytea,
  postal_code bytea,
  lat bytea,
  lng bytea,
  note bytea,
  contact_id bytea,
  -- When false, the client gets no automatic reminders.
  reminders_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  -- The target of the account-scoped foreign keys.
  unique (user_id, id)
);

-- ---------------------------------------------------------------------------
-- trades and service_types: the user's catalogue, copied from the Dart
-- defaults (template_key) and then the user's own
-- ---------------------------------------------------------------------------

create table public.trades (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- Null while a default keeps its localized name.
  name text,
  template_key text,
  sort_order integer not null default 0,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (user_id, id),
  check (name is not null or template_key is not null)
);

create table public.service_types (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  trade_id uuid,
  name text,
  cycle_months integer not null check (cycle_months > 0),
  default_price_grosze integer,
  template_key text,
  sort_order integer not null default 0,
  -- Hidden from pickers, kept for history.
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (user_id, id),
  check (name is not null or template_key is not null),
  -- A deleted trade leaves its types loose.
  foreign key (user_id, trade_id) references public.trades (user_id, id)
    on delete set null (trade_id) deferrable initially deferred
);

-- ---------------------------------------------------------------------------
-- equipment: one serviced item at a client
-- ---------------------------------------------------------------------------

create table public.equipment (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id uuid not null,
  service_type_id uuid not null,
  label bytea,
  count integer not null default 1 check (count > 0),
  note bytea,
  -- Due-date cache, written by the phone (docs/BACKEND_SCHEMA.md, "Due dates").
  last_visit_at date,
  next_due_at date check (isfinite(next_due_at)),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (user_id, id),
  foreign key (user_id, client_id) references public.clients (user_id, id)
    on delete cascade deferrable initially deferred,
  -- No action: a service type in use is archived, never deleted.
  foreign key (user_id, service_type_id) references public.service_types (user_id, id)
    deferrable initially deferred
);

-- ---------------------------------------------------------------------------
-- appointments
-- ---------------------------------------------------------------------------

create table public.appointments (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id uuid not null,
  starts_at timestamptz not null,
  duration_minutes integer not null default 60 check (duration_minutes > 0),
  status text not null default 'planned'
    check (status in ('planned', 'done', 'cancelled', 'no_show')),
  -- The client asked for this hour; the planner must not move it.
  is_time_fixed boolean not null default false,
  -- Order within the local day; null = unordered.
  route_position integer,
  note bytea,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (user_id, id),
  foreign key (user_id, client_id) references public.clients (user_id, id)
    on delete cascade deferrable initially deferred
);

-- ---------------------------------------------------------------------------
-- visits and visit_items
-- ---------------------------------------------------------------------------

create table public.visits (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id uuid not null,
  done_at date not null,
  price_grosze integer,
  note bytea,
  -- The booking this visit fulfilled, if any.
  appointment_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (user_id, id),
  foreign key (user_id, client_id) references public.clients (user_id, id)
    on delete cascade deferrable initially deferred,
  foreign key (user_id, appointment_id) references public.appointments (user_id, id)
    on delete set null (appointment_id) deferrable initially deferred
);

-- One row per (visit, equipment), soft-deleted rows included, so re-ticking an
-- item restores its row.
create table public.visit_items (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  visit_id uuid not null,
  equipment_id uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  unique (visit_id, equipment_id),
  foreign key (user_id, visit_id) references public.visits (user_id, id)
    on delete cascade deferrable initially deferred,
  foreign key (user_id, equipment_id) references public.equipment (user_id, id)
    on delete cascade deferrable initially deferred
);

-- ---------------------------------------------------------------------------
-- devices: push registrations. Only edge functions read the tokens.
-- ---------------------------------------------------------------------------

create table public.devices (
  -- UUID v5(user id, sync_state.device_id), the phone's id minted on first run.
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  push_token text,
  push_provider text check (push_provider in ('fcm', 'unifiedpush')),
  app_version text,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- reminders: every SMS, automatic (the server) or manual (the phone)
-- ---------------------------------------------------------------------------

create table public.reminders (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id uuid not null,
  kind text not null check (kind in ('due', 'appointment', 'manual')),
  equipment_id uuid,
  appointment_id uuid,
  -- For kind = 'due': the due date and how many days before it.
  due_on date,
  offset_days integer,
  send_at timestamptz not null,
  -- Snapshots taken at creation: exactly what was sent.
  phone bytea not null,
  body bytea not null,
  status text not null default 'pending'
    check (status in ('pending', 'sent', 'delivered', 'failed', 'cancelled')),
  -- Delivery, written by the server only.
  provider_message_id text,
  sent_at timestamptz,
  error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now(),
  foreign key (user_id, client_id) references public.clients (user_id, id)
    on delete cascade deferrable initially deferred,
  foreign key (user_id, equipment_id) references public.equipment (user_id, id)
    on delete set null (equipment_id) deferrable initially deferred,
  foreign key (user_id, appointment_id) references public.appointments (user_id, id)
    on delete set null (appointment_id) deferrable initially deferred
);

-- ---------------------------------------------------------------------------
-- tombstones: the id of every row purge_deleted() physically removed, so a
-- phone deletes its copy (sync_pull's and sync_push's "purged") and cannot push
-- it back. No personal data; kept as long as the account (docs/BACKEND_SCHEMA.md,
-- "tombstones").
-- ---------------------------------------------------------------------------

create table public.tombstones (
  -- The purged row's id.
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  -- The purged row's table.
  entity text not null,
  -- The purge transaction's start, compared with sync_pull's since like
  -- server_updated_at.
  purged_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- row_counts: how many rows of each synced table one account stores, for the
-- limits of count_rows() (docs/BACKEND_SCHEMA.md, "row_counts"). n is every row
-- inserted less the purged ones taken off so far: an upper bound, because the
-- purge itself does not lower it.
-- ---------------------------------------------------------------------------

create table public.row_counts (
  user_id uuid not null references auth.users (id) on delete cascade,
  -- The counted table.
  entity text not null,
  n integer not null,
  -- The newest purge (tombstones.purged_at) n takes into account.
  counted_at timestamptz not null default now(),
  primary key (user_id, entity)
);
