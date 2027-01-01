# Rewizyta – Backend schema

## Contents

- [Principles](#principles)
- [Entity overview](#entity-overview)
- [Synced tables](#synced-tables)
  - [`profiles` – one row per account](#profiles--one-row-per-account)
  - [`clients`](#clients)
  - [`trades` – the user's job lines (branże)](#trades--the-users-job-lines-branże)
  - [`service_types` – the user's catalogue](#service_types--the-users-catalogue)
  - [`equipment` – one serviced item at a client](#equipment--one-serviced-item-at-a-client)
  - [`visits`](#visits)
  - [`visit_items` – what was serviced during a visit](#visit_items--what-was-serviced-during-a-visit)
  - [`appointments`](#appointments)
  - [`devices` – push registrations](#devices--push-registrations)
  - [`reminders` – every SMS, automatic or manual](#reminders--every-sms-automatic-or-manual)
  - [`client_links` – a client's portal sign-in](#client_links--a-clients-portal-sign-in)
- [Local-only tables (drift)](#local-only-tables-drift)
  - [`outbox`](#outbox)
  - [`sync_state`](#sync_state)
  - [`profiles` on the phone](#profiles-on-the-phone)
  - [`app_settings`](#app_settings)
- [Remote-only tables](#remote-only-tables)
  - [`purchases` – store receipts](#purchases--store-receipts)
  - [`waitlist_signups` – the mailing list and the promo codes](#waitlist_signups--the-mailing-list-and-the-promo-codes)
  - [`promo_redemptions` – one code per account](#promo_redemptions--one-code-per-account)
  - [`waitlist_launch` – the launch date](#waitlist_launch--the-launch-date)
  - [`waitlist_opt_outs` – purged opt-outs](#waitlist_opt_outs--purged-opt-outs)
  - [`rate_limits` – counters for public endpoints](#rate_limits--counters-for-public-endpoints)
- [Row Level Security](#row-level-security)
  - [`tombstones` – ids that were purged](#tombstones--ids-that-were-purged)
  - [`row_counts` – how many rows an account stores](#row_counts--how-many-rows-an-account-stores)
  - [`account_deletions` – audit trail without personal data](#account_deletions--audit-trail-without-personal-data)
- [Personal data, encryption and retention](#personal-data-encryption-and-retention)
- [Sync support in Postgres](#sync-support-in-postgres)
  - [The wire contract](#the-wire-contract)
  - [`sync_push(changes jsonb) returns jsonb`](#sync_pushchanges-jsonb-returns-jsonb)
  - [`sync_pull(since timestamptz) returns jsonb`](#sync_pullsince-timestamptz-returns-jsonb)
  - [Ids of default-catalogue rows](#ids-of-default-catalogue-rows)
  - [The server's side](#the-servers-side)
- [Due dates](#due-dates)
- [Migrations](#migrations)

Two databases with the same shape: SQLite on the phone (drift) and Postgres on
the server (Supabase). The phone is the source of truth for the technician's
data; the server keeps a copy for reminders and restore. See
[`TRD.md`](TRD.md) for the sync protocol.

## Principles

| Rule | Locally (drift) | Remotely (Postgres) |
|---|---|---|
| Primary keys are UUIDs generated on the phone: v4, or v5 for a default-catalogue row (see "Ids of default-catalogue rows"). | `TEXT` | `uuid` |
| Every synced table has `id, user_id, created_at, updated_at, deleted_at`. | same | plus `server_updated_at` set by trigger; `user_id` not null, → `auth.users` on delete cascade |
| Timestamps are UTC ISO-8601. | `TEXT` (`build.yaml`: `store_date_time_values_as_text`) | `timestamptz` |
| Calendar dates (visit day, due day) are `YYYY-MM-DD`. | `TEXT` | `date` |
| Money is an integer in grosze. | `INTEGER` | `integer` |
| Phone numbers are E.164 (`+48601234567`). Formatting happens in the UI. | `TEXT` | `text`, encrypted to `bytea` (personal data) |
| Enumerations are short lowercase snake_case strings (`no_show`), checked by a constraint. | `TEXT` | `text check (...)` |
| Deletes are soft (`deleted_at`). | same | same; physically deleted only by the nightly purge, which leaves a tombstone, and by account deletion |
| Foreign keys are enforced and checked at commit, so a sync can apply rows in any order. | `DEFERRABLE INITIALLY DEFERRED`, `PRAGMA foreign_keys = ON` | `deferrable initially deferred`, and account-scoped: `(user_id, client_id) → clients (user_id, id)` |
| Every remote table has RLS enabled **and forced**, with one policy: `user_id = auth.uid()`. | – | in the creating migration |
| Personal data is stored encrypted under the user's own key. | plain `TEXT`/`REAL` | `bytea` (see "Personal data, encryption and retention") |

Foreign-key actions matter only for the 30-day purge and account deletion,
the two physical deletes. Rows a client owns go with it (`equipment`, `visits`,
`appointments`, `reminders` cascade from `clients`; `visit_items` from `visits`
and `equipment`); optional links are cleared (`service_types.trade_id`,
`visits.appointment_id`, `reminders.equipment_id` and `appointment_id` set
null); `equipment.service_type_id` has no action, so a service type in use is
archived, never deleted. An FK check bypasses RLS, so every FK between synced
tables carries `user_id` and points at the parent's `unique (user_id, id)`: a
row can only reference a parent of the same account. An optional link is
cleared with `on delete set null (<column>)`, which leaves `user_id` alone.
Every `user_id` references `auth.users` with `on delete cascade`, so deleting
an auth user deletes the account's rows (the Vault key stays until account
deletion drops it).

The local database holds one account, so its indexes leave out `user_id` and
serve the phone's own queries; the indexes listed below are the server's. Every
synced table but `profiles` also has `(user_id, server_updated_at)`: the RLS
policy's column first, and `sync_pull`'s "changed since" scan. The foreign-key
columns that a cascade or a set-null follows have an index that leads with them,
so a purge or an account deletion finds a parent's children without a scan: `equipment (client_id)`,
`visits (client_id, done_at)`, `visit_items (visit_id, equipment_id)` (its unique
key), and, added with the purge (2026-12-03), `appointments (client_id)`,
`visits (appointment_id)`, `visit_items (equipment_id)`, `reminders (client_id)`,
`reminders (equipment_id)` and `reminders (appointment_id)`.
`equipment.service_type_id` and `service_types.trade_id` are found through
`user_id`.

**A new enumeration value is an app change first.** The phone decodes every
pulled row before storing it, and a value it does not know fails the decode
(`EnumConverter` throws `UnknownEnumValueException`), so it never reaches a local table or
a screen. Under rule 12 that makes adding a value expand-then-contract: ship
the build that knows it, and let the server or the other phones write it only
once older builds are gone. Until then the pull skips such a row and reports
it rather than storing it.

## Entity overview

```
 profiles 1 ─── * trades 1 ─── * service_types
     │
     ├── * clients 1 ─── * equipment * ─── 1 service_types
     │        │                │
     │        │                └──── * visit_items * ─── 1 visits ─── 1 clients
     │        ├──── * visits
     │        ├──── * appointments  (a visit may close an appointment)
     │        ├──── * reminders     (kind: due → equipment, appointment → appointments, manual)
     │        └──── * client_links  (portal sign-ins; written by the server, read by the phone)
     └── * devices  (push tokens)

 local only:  outbox, sync_state, app_settings
 remote only: tombstones, row_counts, waitlist_signups, promo_redemptions, waitlist_launch, waitlist_opt_outs, rate_limits, account_deletions
```

## Synced tables

Column types are given as Postgres; the drift mapping follows the table above.
`(std)` stands for `id, user_id, created_at, updated_at, deleted_at`, plus
`server_updated_at` on the server; `created_at` and `updated_at` default to
`now()` there. **enc** marks a personal-data column: `bytea` on the server
(pgp ciphertext from `pii_encrypt`), plain on the phone and in the sync
payload. Built in `supabase/schemas/synced/` (M5); `client_links`,
`clients.email` and `profiles.portal_enabled` come with the client portal.

### `profiles` – one row per account

| Column | Type | Notes |
|---|---|---|
| `user_id` | `uuid` PK → `auth.users` | Also the `id` for sync purposes. |
| `business_name` | `text` | Shown in SMS as `{firma}`. |
| `owner_name` | `text` **enc** | |
| `phone` | `text` **enc** | Callback number in SMS, `{telefon}`. |
| `sms_sender_name` | `text` | Registered alphanumeric sender, e.g. `KOMINIARZ`; null until approved. Only the server changes it (approval). |
| `sms_template` | `text` not null | Default: `Dzień dobry {imie}, zbliża się termin: {usluga} – {termin}. Proszę o kontakt: {telefon}. {firma}` |
| `reminder_offsets_days` | `integer[]` not null | Default `{30, 7}`. Sorted descending. At most 5 values, each from 0 to 365, none null. |
| `reminders_enabled` | `boolean` not null default true | Automatic reminders. When false, the daily job creates no due reminders for this account. |
| `sms_balance` | `integer` not null default 0 | Top-up messages left, spent only after the month's fair-use pool (300 while a pass or the trial is active). Only the server changes it. |
| `timezone` | `text` | Default `Europe/Warsaw`. Stored, but the server does not read it: its jobs use `Europe/Warsaw` for every account. |
| `home_lat`, `home_lng` | `double precision` **enc** | Where the day starts and ends; null = first stop. Usually the technician's home, so encrypted as text like `clients.lat/lng`. |
| `work_start`, `work_end` | `time` | Default `08:00`–`16:00`. |
| `slots_per_day` | `integer` | Default 8. How many visits the technician takes per day. |
| `slot_minutes` | `integer` | Default 60, `> 0`. Length of one visit slot. |
| `travel_speed_kmh` | `integer` | Default 40, `> 0`. Turns straight-line distance into a travel estimate. |
| `route_mode` | `text` not null | `nearest_neighbour` (default), `manual`. |
| `paid_until` | `date` | The last day whose reminders are sent (`claim_due_sms`, with billing on). Starts at sign-up: today in `Europe/Warsaw` + 30. `redeem-promo` moves it to the later of its value and today + 90 days, today being the date in `Europe/Warsaw`; `verify-purchase` (passes, not built yet) will extend it too. Only the server changes it. |
| `portal_enabled` | `boolean` default true | Whether the client portal may show this technician's cards at all (see `client_links`). The switch in Settings. Not built: comes with the portal's migration. |
| `created_at, updated_at, deleted_at` | | |

**The row comes from sign-up.** A trigger on `auth.users` insert
(`handle_new_user()`, `supabase/schemas/pii/`) creates the user's data key and
then the `profiles` row with the defaults above, so a new phone always has a
profile to pull; onboarding (M7) fills `business_name` and the rest. The app
never inserts a profile: `authenticated` may read its row and update only the
user's own settings (the columns above minus `sms_sender_name`, `sms_balance`
and `paid_until`, which the server owns, and `deleted_at`: a profile lives as
long as the account), so `sync_push` writes a profile with a plain `update`. Every sign-up gets a profile, including a future portal-only
user (`TRD.md`, "Client portal", assumes none): the portal has to tell them
apart when it ships. The work hours are `time`; the phone's `PlannerSettings`
counts minutes.

The planning columns are the user's settings for the day planner (see
`TRD.md`, "Day planning"); they sync like everything else so a new
phone gets them back.

### `clients`

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `name` | `text` not null **enc** | Person or company. |
| `phone` | `text` **enc** | E.164, nullable (some clients have none). |
| `address_line` | `text` **enc** | Street and number. |
| `town` | `text` **enc** | |
| `postal_code` | `text` **enc** | |
| `lat`, `lng` | `double precision` **enc** | Geocoded on the phone when address is saved; used for route order. Encrypted as text. |
| `note` | `text` **enc** | Free text: gate code, dog, "call before". |
| `contact_id` | `text` **enc** | Device contact identifier if imported; helps re-import. |
| `reminders_enabled` | `boolean` not null default true | When false, the client gets no automatic reminders: the daily job creates none, and the sending job cancels a pending one and never claims it. Not encrypted, the jobs read it. Turning it on again brings nothing back. |
| `email` | `text` | Typed by the technician for the client portal, and nothing else; stored trimmed and lower-cased (a check enforces it). Null for most clients. |

No index on `name` or `phone`: ciphertext is neither ordered nor searchable,
and the client list and the caller lookup run on the phone. The portal's claim
matches `email` across technicians, so with encryption it needs a keyed hash
of the address to index; that is the portal's to design.

### `trades` – the user's job lines (branże)

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `name` | `text` | The user's name for the trade. Null while a default keeps its localized name (`Kominiarz`); set when the user renames it or creates their own. |
| `template_key` | `text` | The `TradeTemplate` it was copied from, snake_case (`chimney`, `gas`, `boiler`); null for a user-created trade. |
| `sort_order` | `integer` not null default 0 | |
| `is_archived` | `boolean` not null default false | |

Unique `(user_id, template_key)` where `template_key is not null`, so a default
is copied at most once per user. Check: `name` or `template_key` is not null.

### `service_types` – the user's catalogue

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `trade_id` | `uuid` → `trades` | Groups the pickers; null allowed for a loose type. |
| `name` | `text` | The user's name for the type; null while a default keeps its localized name. |
| `cycle_months` | `integer` not null, `> 0` | 12, 3, 6 … |
| `default_price_grosze` | `integer` | Pre-fills the visit form. |
| `template_key` | `text` | The `ServiceTypeTemplate` it was copied from, snake_case (`chimney_inspection`); null for a user-created type. |
| `sort_order` | `integer` | |
| `is_archived` | `boolean` default false | Hidden from pickers, kept for history. |

Unique `(user_id, template_key)` where `template_key is not null`. Check: `name`
or `template_key` is not null, and `cycle_months > 0`.

**Defaults are not a table.** `rewizyta_models` ships the default catalogue as
two enums, `TradeTemplate` and `ServiceTypeTemplate`: keys, which service types
belong to which trade, and their cycles. Names are not stored: the
row holds the enum in `template_key` and a null `name`, and the UI shows the
localized name (`catalogTrade…` / `catalogServiceType…` in `app_pl.arb`, through
`localizedName(context.l10n)` in `rewizyta_view_models`) until the user renames
it; clearing the name brings the default back. Onboarding lets the user tick
trades; `CatalogService.copyDefaults` then inserts the user's own `trades` and
`service_types` rows, with UUID v5 ids from the user id and the
`template_key` while signed in (see "Sync support in Postgres"). After that
every value is the user's: rename, change the cycle or price, archive, add
types, add a custom trade. Anything that renders outside the app (the SMS `{usluga}` placeholder, e-mails, the client portal)
needs a name for a null `name` too. The server keeps its own copy of the default
names, generated from the app's (decided 2026-12-04): `deno task catalog:names`
(from `supabase/`) reads the `ServiceTypeTemplate` values in
`default_catalog.dart` and their `catalogServiceType…` strings in `app_pl.arb`
and writes `functions/_shared/catalog/default_names.ts`, keyed by
`template_key`; a test in `deno task check` (CI's edge-functions job) fails
while the committed file is stale, and the generator fails for a template with
no name. Renderers call `serviceTypeName(row)` (`_shared/catalog/`): `name`,
else the default's name, else a neutral `przegląd` with a warning for a key the
deployed functions do not know yet. The rejected options: writing the
localized name into `name` on copy (it would end "null means the default",
and a fixed ARB string would never reach copied rows) and having the phone
push a rendered name (`due` reminders are made by the server while the phone
may be offline). Trades get the same treatment the day something outside the
app names one. Polish only for now; a second language makes the map per
locale and adds a language to `profiles`. "Restore defaults" re-inserts
only the templates whose `template_key` is missing and restores soft-deleted
ones. Two users can therefore have different cycles for the same template, and
a self-hoster changes the defaults in `default_catalog.dart` and the ARB file,
then runs `deno task catalog:names`.
Initial catalogue:

| Trade | Service type | Cycle |
|---|---|---|
| `chimney` Kominiarz | `chimney_inspection` Przegląd przewodów kominowych | 12 |
| | `chimney_sweep_solid` Czyszczenie – paliwo stałe | 3 |
| | `chimney_sweep_gas` Czyszczenie – gaz | 12 |
| `gas` Serwisant gazowy | `gas_installation_check` Kontrola szczelności instalacji | 12 |
| `boiler` Serwisant kotłów | `boiler_service` Przegląd kotła | 12 |

### `equipment` – one serviced item at a client

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `client_id` | `uuid` → `clients` not null | |
| `service_type_id` | `uuid` → `service_types` not null | Determines the cycle. |
| `label` | `text` **enc** | e.g. `Komin – kuchnia`. |
| `count` | `integer` not null default 1, `> 0` | Number of identical items (three flues). |
| `note` | `text` **enc** | |
| `last_visit_at` | `date` | **Cache.** Latest `visits.done_at` among this equipment's `visit_items`. |
| `next_due_at` | `date` | **Cache.** `last_visit_at + cycle_months`; null = never serviced, treated as due now. Finite dates only. |

Indexes: `(user_id, next_due_at)` for the due list and the daily job, `(client_id)`.

### `visits`

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `client_id` | `uuid` → `clients` not null | |
| `done_at` | `date` not null | Day precision is enough. |
| `price_grosze` | `integer` | Total for the visit. |
| `note` | `text` **enc** | What was found / done. |
| `appointment_id` | `uuid` → `appointments` | The booking this visit fulfilled, if any. |

Index: `(client_id, done_at desc)`.

### `visit_items` – what was serviced during a visit

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `visit_id` | `uuid` → `visits` not null | |
| `equipment_id` | `uuid` → `equipment` not null | |

Unique `(visit_id, equipment_id)`. Saving or deleting rows here recomputes the
equipment caches. The id is `UUID v5(namespace = visit_id, name =
equipment_id)` (`VisitsService.saveVisit`), so two phones that tick the same
item write one row instead of a permanent unique violation, and re-ticking a
soft-deleted item restores that row.

### `appointments`

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `client_id` | `uuid` → `clients` not null | |
| `starts_at` | `timestamptz` not null | |
| `duration_minutes` | `integer` not null default 60, `> 0` | |
| `status` | `text` not null default `planned` | `planned`, `done`, `cancelled`, `no_show`. |
| `is_time_fixed` | `boolean` not null default false | The client asked for this hour; the optimiser must not move it. |
| `route_position` | `integer` | Order within the day, set by the optimiser or by drag-and-drop; 0-based within the local day. Null = unordered; unordered rows follow the ordered ones by start. |
| `note` | `text` **enc** | |

Index: `(user_id, starts_at)` for day and week views. "Booked" in the due list
means a `planned` appointment for the client with `starts_at >= today`.

A client has one open booking: booking again moves it (new `starts_at`,
`route_position` cleared) instead of adding a row. Status changes:

- `planned` → `done` when a visit is recorded for it, in the same transaction
  as the visit (`VisitsService.saveVisit`): the visit names it
  (`visits.appointment_id`), or a new visit takes the client's earliest planned
  appointment on the visit's day.
- `done` → `planned` when that visit is deleted, and back to `done` when the
  delete is undone.
- `planned` → `cancelled` ("Odwołaj wizytę") and `planned` → `no_show`, set by
  the technician; a visit never overrides either.
Travel distance and time between stops are computed on read from
`clients.lat/lng` and the profile's `travel_speed_kmh`; they are never stored.

### `devices` – push registrations

| Column | Type | Notes |
|---|---|---|
| (std) | | `id` is `UUID v5(namespace = user_id, name = sync_state.device_id)`, see below. |
| `platform` | `text` not null | `android`, `ios`. |
| `push_token` | `text` | From `PushNotificationsService.getToken()`; rotated on refresh. |
| `push_provider` | `text` | `fcm`, `unifiedpush`; tells the sending function which adapter to use. Not written yet: the FCM adapter (M7) sets it. |
| `app_version` | `text` | Not written yet. |
| `last_seen_at` | `timestamptz` | Not written yet. |

One row per phone and account. `sync_state.device_id` is a UUID v4 the phone
mints on first use; the row id is its UUID v5 in the user's id
(`DevicesService`), so it stays the same across restarts, and another account
gets another id instead of a primary-key clash. While signed in, the phone
writes the row when it has no live row with the current token: at sign-in, on
a token refresh, never on a start with nothing new. It writes only once the
session's account has completed its first pull on the phone
(`SyncStatus.restoredUserId`, the restore gate's test), so nothing is written
for another account than the one whose data the phone holds. When another
account signs in, the sync wipes the previous account's data and pulls the
new one's; the row is written as that pull lands. The wipe keeps
`device_id`, so an account that comes back gets its own row again (same id)
instead of a second live row with the same token.

Sign-out writes nothing. A soft delete could not reach the server: the sync
needs a session of the same account, and that account's return restores the
row first. A local wipe does not reach it either. Until the sign-out slice
deletes the token at the vendor (`deleteToken()`, so pushes to it fail) or
pushes a soft delete of the row before the session ends, the server keeps
pushing to the phone while it is signed out or used by another account.

Only edge functions read tokens; the app never addresses another device.

### `reminders` – every SMS, automatic or manual

| Column | Type | Notes |
|---|---|---|
| (std) | | |
| `client_id` | `uuid` → `clients` not null | |
| `kind` | `text` not null | `due` (service due), `appointment` (confirmation, V1), `manual`. |
| `equipment_id` | `uuid` → `equipment` | For `due`: set when the reminder covers one piece of equipment, null when it covers more. |
| `appointment_id` | `uuid` → `appointments` | For `appointment`. |
| `due_on` | `date` | The due date the reminder is about (for `due`). |
| `offset_days` | `integer` | 30, 7 … (for `due`). |
| `send_at` | `timestamptz` not null | When it should go out. |
| `phone` | `text` not null **enc** | Snapshot at creation. |
| `body` | `text` not null **enc** | Rendered snapshot; what was actually sent. |
| `status` | `text` not null default `pending` | `pending`, `sent`, `delivered`, `failed`, `cancelled`. |
| `provider_message_id` | `text` | From the gateway. |
| `sent_at` | `timestamptz` | |
| `error` | `text` | Gateway error, if any. |

Unique partial index `(client_id, due_on, offset_days) where kind = 'due'`
makes the daily job idempotent: one reminder per client, due date and offset, so
services due on the same date share one SMS. The guard is the index together
with soft delete: a cancelled or soft-deleted reminder keeps its row, so it
holds its place and is never recreated (until the purge, long after its day).
Index `(user_id, status, send_at)` per account, and a partial index
`(updated_at, id) where kind = 'due' and status = 'pending'` for the sender's
queue.

The daily job reads and writes through `due_reminder_accounts()`,
`due_reminders_to_create(user, now)` and `create_due_reminders(user, reminders)`,
and the sending job through `settle_due_sms()`, `claim_due_sms(p_billing boolean default true)`,
`finish_due_sms(id, provider_message_id, error)` and `release_due_sms(id)`, and
the delivery webhook through `record_sms_delivery(id, provider_message_id,
error)`, all executable by `service_role` only (`TRD.md`, "SMS on the server").
Both jobs leave out a client with `clients.reminders_enabled` false.

A claim sets `failed` with `error` `unreadable` and, when `p_billing` is true
(or omitted), `unsupported_number` (not `+48` and nine digits) or `too_long`
(more than three SMS). The index `reminders (user_id, sent_at) where sent_at is
not null` serves its counts of the month's messages (300) and the day's (50).

After a delivery report, `delivered` means the SMS reached the phone; it
replaces every other status and clears `error`. `failed` means it did not, and
keeps `sent_at`, because the message was sent (unlike a refusal at send time,
which clears it). A report never fails a row that is already `delivered`,
`failed` or `cancelled`. When no final report comes, the row stays `sent`.

`sent` without a `provider_message_id` means the reminder was claimed for
sending and no gateway id was stored: a send in flight, a run cut off in the
middle, or a gateway that already had the message. It may or may not have gone
out, and it is never sent again.

Automatic reminders are created by the server, manual ones by the app; both
sync like any other row, so the app can show the full message history.

The server owns delivery. The phone may create `manual` reminders and change a
reminder only while it is `pending`: a manual one to edit or cancel it, an
automatic one (`due`, `appointment`) only to cancel it or set `deleted_at`,
every other column keeping its value, so the daily job's duplicate guard
(`client_id`, `due_on`, `offset_days`) and the message stay the server's. It
never writes `provider_message_id`, `sent_at` or `error`, and never moves
`status` anywhere but `pending` → `cancelled`. `sync_push` enforces this rather
than trusting last-write-wins, so a phone cancelling a stale copy cannot undo a
`sent` or `delivered` status. The database holds the phone to these rules
whatever the path, because `sync_push` runs as the caller and the caller can
reach the table through the Data API too: the three delivery columns are left
out of `authenticated`'s column grants, and the trigger
`reminders_check_phone_write()` refuses (SQLSTATE 42501) a new row from
`authenticated` that is not `manual` or not `pending` / `cancelled` (a message
cancelled offline arrives already cancelled), and an update of a row that is no
longer `pending`, to a status other than `pending` or `cancelled`, of `kind`,
or of an automatic reminder's value in any column but `status`, `updated_at`
and `deleted_at`. It compares values, not which columns were set, because
`sync_push` writes every column the phone's row carries; `phone` and `body`
are compared decrypted, because `sync_push` encrypts them again. An upsert of
an existing row is judged as the update it becomes. The server's roles pass.

### `client_links` – a client's portal sign-in

One row per (client card, portal sign-in). Planned with the client portal
(after MVP, see `TRD.md`, "Client portal"). Written by the server
only, by the functions below and the daily reminder job; the phone pulls it
like `reminders` and never pushes it (`sync_push` ignores the table).

| Column | Type | Notes |
|---|---|---|
| (std) | | `user_id` is the technician who owns the card. `deleted_at` revokes the link. |
| `client_id` | `uuid` → `clients` not null | |
| `portal_user_id` | `uuid` → `auth.users` | The client's portal sign-in; null while an invitation is unclaimed. |
| `source` | `text` | `email` (the card's `email` matched the sign-in's verified address), `invite` (the link in the reminder SMS), `phone` (stage 2: a verified number matched `clients.phone`). |
| `invite_token` | `text` unique | For `invite`: eight characters of Crockford base32 like `promo_code`, minted by the daily job when it renders a message with `{portal}` and reused by later messages to the same card; cleared on claim. |
| `invite_expires_at` | `timestamptz` | Pushed forward on each send; an expired, unclaimed invitation is purged. |
| `claimed_at` | `timestamptz` | When `portal_user_id` was set. |

Unique partial indexes `(client_id) where source = 'invite' and portal_user_id is null`
(one open invitation per card) and `(client_id, portal_user_id) where deleted_at is null`
(one live link per pair). Index `(portal_user_id)` for the overview.

RLS is the standard technician policy, so the phone pulls its own links. A
portal user has no policy on any table and reaches rows only through these
functions, `security definer` with a pinned `search_path`, executable by
`authenticated`:

| Function | Does |
|---|---|
| `portal_claim_links()` | Inserts an `email` link for every non-deleted card whose `email` equals the caller's verified address (`auth.users.email_confirmed_at` set) and has no live link to the caller. |
| `portal_claim_invite(token)` | Binds an open invitation to the caller: sets `portal_user_id` and `claimed_at`, clears the token. False for an unknown, claimed or expired token. At most ten attempts per account per hour through `rate_limit_hit('portal_claim:<uid>', …)`, so the short token cannot be enumerated. |
| `portal_overview()` | Calls `portal_claim_links()`, then returns JSON: for each technician with `profiles.portal_enabled` and a live link to the caller, `business_name`, `owner_name`, `phone`, and their linked, non-deleted cards with equipment (`label`, service type `name`, `last_visit_at`, `next_due_at`), `planned` appointments with `starts_at >= today`, and visits (`done_at` plus the labels of their items). Never `price_grosze`, any `note`, the address, `lat/lng` or anything about another client. |

A trigger on `clients` soft-deletes the card's `email` links whenever `email`
changes, so clearing the field is how the technician revokes one link;
`profiles.portal_enabled = false` hides all of them at once. None of this adds
a second policy to a synced table: the own-rows rule below stays the only one.

## Local-only tables (drift)

### `outbox`

| Column | Type | Notes |
|---|---|---|
| `id` | `INTEGER` PK autoincrement | Push order. |
| `entity` | `TEXT` | Table name. |
| `entity_id` | `TEXT` | Row id. |
| `op` | `TEXT` | `upsert` or `delete`. |
| `payload` | `TEXT` | Full row as JSON. |
| `created_at` | `TEXT` | |
| `attempts` | `INTEGER` default 0 | Server answers in a row that rejected the entry; 0 after a 23503. |
| `last_error` | `TEXT` | `<sqlstate>: <message>` of the last rejection. |

Written with the row in one transaction (`OutboxWriter.upsertSynced`). A newer
write to the same row replaces its pending entry: the payload is the whole
row, so only the latest one has to reach the server.

### `sync_state`

Key/value. Keys: `last_pulled_at` (server time from the last successful pull),
`device_id`, `user_id` (the account whose rows the phone
syncs, stored by the first sync), `incomplete_equipment` (equipment whose
history a pull skipped, whose cache the sync never recomputes),
`purged_default_ids` (default-catalogue ids the server purged, so a default
copied again takes a v4 id), `deletion_sent_for` (the user id of an account
whose deletion was sent; removed once the account proves to be there, see TRD,
"Triggers"). A sign-in by another account, and the end of a session after a
deletion was sent, wipe every key but `device_id` with the account's rows
(`SyncRepository.wipe()`). The device id stays: the `devices` row id is
its UUID v5 in the user's id, so it is per account anyway (see "devices").

### `profiles` on the phone

Not local-only: the phone's copy of the synced `profiles`, the account's row
as the last pull left it, keyed by `user_id` like the
server, with every column the pull sends, the server-owned ones too (an
incremental pull sends the row again only when it changes).
`reminder_offsets_days` is JSON text; `work_start` and `work_end` keep the
`time` text as pulled. The pull writes it, and so does Ustawienia
(`ProfilesRepository.upsert`: the row and an outbox row in one transaction,
settings columns only; `ProfileService.save` validates and normalises, and
`ProfileService.setRemindersEnabled` is the second writer, for the automatic
reminders switch); the day planner reads its planning columns (`TRD.md`, "Day planning").

### `app_settings`

Key/value for device-only preferences: `onboarding_done`, `theme_mode`,
`contacts_import_done`, `analytics_consent`. Nothing here is synced. A sign-in
by another account deletes the account's keys (`onboarding_done`,
`contacts_import_done`, `analytics_consent`) with its rows and keeps the device's
preferences (`theme_mode`).

## Remote-only tables

### `purchases` – store receipts

One row per verified store transaction; the idempotency record for
`verify-purchase`. Never synced to the phone; the app reads the outcome through
`profiles`.

| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` → `auth.users` | |
| `store` | `text` | `play` now, `app_store` later. |
| `product_id` | `text` | `pass_12m`, `pass_1m`, `sms_200`. |
| `purchase_token` | `text` unique | Play purchase token (or App Store transaction id). Unique, so a replayed token cannot grant twice. |
| `granted_days` | `integer` | Days added to `paid_until`; 0 for top-ups. |
| `granted_sms` | `integer` | Messages added to `sms_balance`; 0 for passes. |
| `amount_grosze` | `integer` | Net price at purchase time, for reporting. |
| `verified_at` | `timestamptz` | |
| `created_at` | `timestamptz` | |

RLS: the user can `select` their own rows; only the service role writes.

### `waitlist_signups` – the mailing list and the promo codes

| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` PK default `gen_random_uuid()` | |
| `email` | `text` not null, unique | Stored trimmed and lower-cased (a check enforces it), so the plain unique constraint is case-insensitive. |
| `trade` | `text` | `chimney`, `gas`, `boiler`, `other`; optional. |
| `source` | `text` | UTM / referrer. |
| `answers` | `jsonb` | The waitlist survey: option keys per question (a list for multiple choice) and `<question>_other` free text up to 200 characters, validated by `functions/_shared/waitlist/survey.ts`. Must be an object, at most 4,000 characters. The price in the `would_pay` question is the one on the page at `created_at`. |
| `phone` | `text` | E.164, optional, for a call-back. Only with `consented_at` (a check enforces it); stored only when the first sign-up ticks consent, cleared on unsubscribe. |
| `consented_at` | `timestamptz` | When the first sign-up ticked "contact me about Rewizyta"; kept after an opt-out as the record of it. Mail beyond the first still needs `confirmed_at`. |
| `confirm_token` | `text` unique | Random 32 bytes, base64url. Cleared on confirmation. |
| `signup_mailed_at` | `timestamptz` | When the last confirmation or code-reminder mail went out. A repeat sign-up within 15 minutes sends nothing. |
| `confirmed_at` | `timestamptz` | Double opt-in. Null = never mail again except the confirmation itself, and `redeem_promo()` does not pay the code out. |
| `unsubscribe_token` | `text` not null unique | Lives for the row's lifetime; every mail links to it. |
| `unsubscribed_at` | `timestamptz` | Set by `waitlist-unsubscribe`; the row is kept as the opt-out record for 30 days, then `waitlist_purge()` replaces it with a hash in `waitlist_opt_outs`. Cleared only by confirming a new link after re-subscribing. |
| `last_mailed_at` | `timestamptz` | Stamped by `waitlist_claim_launch_mail()`; null means "has not had the launch mail". |
| `promo_code` | `text` not null unique | Human-typeable, e.g. `REWI-7K3M-9QZT`: Crockford base32 without the vowels A and E, 30^8 codes. Generated on sign-up and shown on the page, only to a new address. |
| `promo_reward` | `text` default `'trial_90d'` | `sms_100`, `trial_90d`; the campaign decides. The waitlist page promises three free months, so the default is `trial_90d` and earlier rows were backfilled (`*_waitlist_promo_reward.sql`). A campaign with another reward changes the default in a new migration. |
| `redeemed_at` | `timestamptz` | When `redeem_promo()` paid the code out. Set means used, for good. |
| `redeemed_by` | `uuid` → `auth.users` | The account that used it. One code, one account. Null again once that account is deleted; the code stays used. |
| `created_at` | `timestamptz` default `now()` | |

No user rows. RLS enabled and forced with **no** policy, and every grant to
`anon` and `authenticated` revoked; only the `waitlist-*` and `redeem-promo`
edge functions (service role) touch it, through SQL functions that are
executable by `service_role` alone:

| Function | Does |
|---|---|
| `waitlist_signup(email, trade, source, answers, phone, consent)` | From the day in `waitlist_launch` on (today being the date in Europe/Warsaw) it returns `status = closed` with the other four fields null and writes nothing, the same for every address. Before that it inserts or finds the address and says which mail to send: `confirm` (new, pending or re-subscribing), `code` (already confirmed) or none (throttled). Anyone can type any address, so a repeat changes none of the stored data (answers, phone, consent, trade, source); it only issues a confirmation link when needed. A re-subscription stays opted out until that link is used; an address in `waitlist_opt_outs` comes back as a new row that is already unsubscribed (`status = resubscribed`). The phone is stored only with consent. The last three arguments default to null/false, so the three-argument call still works. |
| `waitlist_confirm(token)` | Sets `confirmed_at`, clears the token and any opt-out (a token on an unsubscribed row came from a re-subscription), including the address's `waitlist_opt_outs` hash; false for a used or unknown token. |
| `waitlist_unsubscribe(token)` | Sets `unsubscribed_at` (idempotent), clears any pending confirm token and the phone number (its consent is withdrawn). |
| `waitlist_claim_launch_mail()` | Takes the next confirmed, subscribed address that has not had the launch mail (oldest `created_at`, then `id`), stamps `last_mailed_at` and returns `id`, `email`, `promo_code`, `unsubscribe_token`; no row when none is left. At most one row per call, and two runs at the same time never get the same address (`for update skip locked`). |
| `waitlist_release_launch_mail(id)` | Sets `last_mailed_at` back to null when the mail was not sent; an unknown id changes nothing. |
| `redeem_promo(user_id, code)` | Pays a code (`REWI-XXXX-XXXX`) out to an account, in one transaction, and returns `{status, paid_until}`. Counts the try (10 an hour per account, else `rate_limited`), locks the profile (none is an error), then the code's row: `unknown_code`; `redeemed` with nothing changed when this account already used it (while the code's row exists); `code_used`; `unconfirmed` for a row without `confirmed_at`, with nothing written; `account_redeemed` when the account used another code (its `promo_redemptions` row exists). A reward other than `trial_90d` is an error and leaves the code unused. Otherwise it sets `redeemed_at` and `redeemed_by`, writes the `promo_redemptions` row, extends `profiles.paid_until`, moves the profile's `updated_at` one microsecond past its own value and returns `redeemed`. `paid_until` is set only with `redeemed`. |

Tokens are 256-bit random values looked up through their unique index, so
there is nothing to learn from timing. The reward lands on `profiles`
(today only `paid_until`; nothing pays out `sms_100` yet) inside the same
transaction as `redeemed_at`.

### `promo_redemptions` – one code per account

| Column | Type | Notes |
|---|---|---|
| `user_id` | `uuid` PK → `auth.users`, on delete cascade | The primary key keeps it to one code per account. |
| `redeemed_at` | `timestamptz` not null default `now()` | |

Written by `redeem_promo()` in the same transaction as the profile change. No
e-mail, code or address. RLS enabled and forced with no policy, and every grant
to `anon` and `authenticated` revoked. Not synced, so it is not in the account
export.

### `waitlist_launch` – the launch date

| Column | Type | Notes |
|---|---|---|
| `id` | `boolean` PK default `true`, `check (id)` | Keeps it to one row. |
| `launched_on` | `date` not null | The day the app was launched, in Europe/Warsaw. A check refuses a date before 2027-01-01, because a mistyped year would delete the whole list the next night. |

No row means not launched yet; no migration inserts one. The owner sets it by
hand on each project (`supabase/README.md`, "The launch date"). From that day on
`waitlist_signup()` answers `closed` and writes nothing; confirming,
unsubscribing, the launch mail and `redeem_promo()` do not look at it. A date
moved to the future opens the sign-up again. RLS enabled and
forced with no policy, every grant to `anon` and `authenticated` revoked, and
`service_role` may only read it.

### `waitlist_opt_outs` – purged opt-outs

| Column | Type | Notes |
|---|---|---|
| `email_hash` | `bytea` PK | `waitlist_email_hash(email)`: HMAC-SHA-256 of the stored address under the key in the one-row `waitlist_opt_out_key` table, drawn once per project by the migration. Never the address. |
| `created_at` | `timestamptz` default `now()` | When the row was purged. |

`waitlist_purge()` runs daily at 02:30 UTC (`pg_cron` job `waitlist-purge`): it
deletes every `waitlist_signups` row unsubscribed 30 or more days ago and, from
the day `waitlist_launch.launched_on` plus 12 months (that day included, today
being the date in Europe/Warsaw), every row. It writes the hash of each deleted
unsubscribed address here and nothing for the others, and deletes `rate_limits`
windows older than a day. It never deletes from this table or from
`promo_redemptions`. A promo code not used by the 12-month deletion is gone with
its row, and `redeem_promo()` answers `unknown_code`. Executable by nobody but
the job's owner. `waitlist_opt_outs` and `waitlist_opt_out_key` are service role
only, like `waitlist_signups`.

### `rate_limits` – counters for public endpoints

| Column | Type | Notes |
|---|---|---|
| `key` | `text` | `<endpoint>:<hmac>`: an HMAC-SHA-256 of the caller's IP under the `WAITLIST_IP_SALT` function secret, never the address. `<endpoint>:*` counts everyone together. `redeem_promo:<user_id>` counts one account's tries at a promo code, under its id as it is. |
| `window_start` | `timestamptz` | Start of the fixed window (`date_bin`). |
| `hits` | `integer` | |

Primary key `(key, window_start)`. `rate_limit_hit(key, max, window)` counts a
hit and returns whether the caller is still within `max`; it deletes windows
older than a day as it goes, and the daily `waitlist_purge()` catches the
windows nobody hit since, so the table never holds more than a day of
pseudonymous keys. Service role only, like `waitlist_signups`.

### `keepalive` – the last keepalive ping

One row (`id boolean primary key check (id)`) with `pinged_at timestamptz`.
`keepalive()` updates it, so the scheduled ping is a real table write that the
free tier counts as activity, and `pinged_at` shows when the last ping landed.
RLS forced, no policy, no grants to the API roles.

## Row Level Security

Every table created in `supabase/migrations/` ends with:

```sql
alter table public.<t> enable row level security;
alter table public.<t> force row level security;
create policy "<t>: own rows" on public.<t>
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
revoke all on table public.<t> from anon, authenticated;
grant select, insert, update on table public.<t> to authenticated;
```

`(select auth.uid())` is evaluated once per statement instead of once per row.
`anon` gets nothing; `authenticated` never gets `delete`, because deletes are
soft and the physical ones (purge, account deletion) run as the server.
`profiles` and `reminders` narrow the grant to the columns the phone may write
(see their sections). The generated migration also grants `service_role` the
full set, which hosted projects stopped doing by default for new tables on
2026-10-30.

`profiles` uses `user_id` as well. `waitlist_signups`, `promo_redemptions`, `waitlist_launch`, `rate_limits` and `row_counts` get RLS with no policy.
A portal user (client portal, after MVP) matches no policy anywhere and reads
only through the `portal_*` functions described under `client_links`.
`anon` may run two functions, `public.keepalive()` and
`reminder_jobs_status()` (see "Reminder jobs"). `keepalive()` stamps the
`keepalive` row (security definer, its only write) and returns `'ok'`. It
exists only so the scheduled workflow can keep a free-tier project awake.
The API roles never get `bypassrls`, table ownership or superuser.
`tool/check_rls.sql` fails if any table in `public` lacks enabled and forced
RLS or has a policy that is `true`, if `anon` or `authenticated` may execute
a function in `public` (triggers aside) that is not on its allowlist (by role
and signature: `keepalive()` for both; `reminder_jobs_status` for `anon`; `sync_push`, `sync_pull`,
`sync_decrypt`, `sync_watermark`, `pii_encrypt` and `pii_decrypt` for
`authenticated`), or if a `security definer` function in `public` does not set
`search_path`. A new function callable through the Data API goes on the list
on purpose. CI's backend job and `melos run db:test` run it (`supabase db
query --local -f tool/check_rls.sql`).

Two pgTAP files in `supabase/tests/database/` test the same rules in more
detail. They read the tables, grants and functions from the database catalog, so
a new one fails, by name, until it is listed or has a fixture row:

- `access_rules.test.sql`: every table has RLS enabled and forced; a table with
  a `user_id` that `authenticated` can read or write has the one policy above
  (`for select` without a `with check` when it is read-only, like `tombstones`);
  the grants of `anon`, `authenticated` and `public` on tables, views, sequences
  and columns equal a list; so do the functions that `anon`, `authenticated` and
  `service_role` may execute; every `security definer` function has an empty
  `search_path`, and the ones a user or an anonymous caller may run equal a list
  with a reason for each.
- `account_isolation.test.sql`: two accounts with a row in every table a user can
  read. One reads, inserts, updates, pushes and pulls with the other's ids,
  `user_id` and parents, and nothing of the other is returned, changed or linked.
  Calls without a valid session, or with the session of a deleted account, are
  refused or return nothing.

When you add something:

| New | Where it goes |
|---|---|
| A table, a view, a sequence or a column grant the API roles may use | `expected_grants` in `access_rules.test.sql` |
| A synced table | also a row in `pg_temp.fixture()` in `account_isolation.test.sql` |
| A function one of the three roles may execute, trigger functions included | `expected_callers` in `access_rules.test.sql`, and the allowlist in `tool/check_rls.sql` when it is `anon` or `authenticated` |
| A `security definer` function for a user or an anonymous caller | also `expected_definers`, with the reason |

### `tombstones` – ids that were purged

| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` PK | The purged row's id. Ids are unique across tables (v4, or v5 of a template key, and trade and service-type keys differ). |
| `user_id` | `uuid` not null → `auth.users` on delete cascade | RLS as usual. |
| `entity` | `text` not null | The purged row's table. |
| `purged_at` | `timestamptz` not null default `now()` | The purge transaction's start, compared with a pull's `since` like `server_updated_at`. |

Index `(user_id, purged_at)` for the pull and `(user_id, entity, purged_at)` for
`count_rows()` ("row_counts"). RLS enabled and forced; one policy,
`for select to authenticated` on `user_id = auth.uid()`; `authenticated` may only
read, `anon` gets nothing. Only `purge_deleted()` writes rows, as `postgres`.
Built in `supabase/schemas/synced/` (M5, 2026-12-03), tested in
`supabase/tests/database/purge.test.sql`.

`sync_push` refuses any row whose id is here, so a phone that was offline past
the retention window cannot resurrect a purged client; both sync RPCs return the
ids under `purged` and the phone deletes its copy ("The wire contract").

**Lifetime: as long as the account.** A tombstone holds no personal data (an id,
a table name, a time), and it goes with the account through the cascade from
`auth.users`. It is never expired: a phone offline for any length of time, or a
default-catalogue row re-seeded under its deterministic v5 id, must still be
refused. The cost is a few dozen bytes per purged row.

**Written by a trigger.** `tombstone_purged_row`, `after delete … for each row
when (current_setting('rewizyta.purging', true) = 'on')`, is on every synced
table but `profiles`. A foreign-key action is an ordinary delete on the child
table, so a client's equipment, visits, visit items, appointments and reminders
each get their own tombstone without the purge listing them. Only
`purge_deleted()` switches the flag on, for its own statements, so account
deletion's cascade queues no trigger event and writes nothing: a tombstone never
outlives its account. An id already in the table (another account that reused
it) keeps its first tombstone (`on conflict do nothing`) rather than fail the
night.

**`purge_deleted()`** runs nightly at 03:00 UTC from `pg_cron` (job
`purge-deleted`, as `postgres`); no API role may run it, the service role
included. It is all or nothing, one statement per table so each sees the
cascades of the ones before:

1. `clients`, `visits`, `visit_items`, `equipment`, `appointments`, `devices`:
   `deleted_at` set and `server_updated_at` more than 30 days ago (a client takes
   its children with it). The 30 days run from the row's last
   `server_updated_at`. Rows with an optional link (`visits`, `reminders`) go
   before the rows they link to, because clearing a link stamps them again.
   No nightly job writes to deleted rows over and over: `settle_due_sms()`
   cancels or expires a pending reminder once, and a link is cleared once.
2. `reminders`: the same, or `send_at` more than 12 months ago, whatever the
   status.
3. `service_types`: the same, once no equipment, deleted or not, points at it.
   That key has no delete action, so a type in use would fail the whole run at
   commit; it is purged the night after its last equipment goes.
4. `trades`: the same; their service types keep living with `trade_id` cleared.
5. `auth.audit_log_entries` older than 30 days.

Set-null actions (`visits.appointment_id`, `reminders.equipment_id` and
`appointment_id`, `service_types.trade_id`) are updates: they bump
`server_updated_at` but not `updated_at`, and the phone clears the same links
with its own foreign keys when it deletes the parent. Anything that aborts the
run (a deadlock with a push, a push adding equipment to a soft-deleted service
type between the check and the commit) rolls back the whole night, and the next
night retries. Measured locally (2026-12-03): 15,000 soft-deleted clients with
an appointment, a visit, a visit item, an equipment row and a reminder each,
90,000 rows and tombstones, took 4.8 s; `postgres` has no statement timeout.

### `row_counts` – how many rows an account stores

One account stores at most this many rows in each table, soft-deleted rows
waiting for the purge included. The numbers are far above what one technician
needs; they bound the work of the daily job.

| Table | Rows per account |
|---|---|
| `clients` | 5,000 |
| `equipment` | 20,000 |
| `visits` | 50,000 |
| `appointments` | 50,000 |
| `visit_items` | 100,000 |
| `service_types` | 500 |
| `trades` | 50 |
| `devices` | 100 |
| `reminders` | 100,000 (automatic and manual) |

`profiles` has no limit: one row per account, made at sign-up.

| Column | Type | Notes |
|---|---|---|
| `user_id` | `uuid` → `auth.users` on delete cascade | PK with `entity`. |
| `entity` | `text` | The counted table. |
| `n` | `integer` not null | Every row inserted less the purged rows taken off so far: an upper bound of the rows stored. |
| `counted_at` | `timestamptz` not null default `now()` | The newest purge (`tombstones.purged_at`) that `n` takes into account. |

RLS enabled and forced with no policy, and no grant to `anon`, `authenticated`
or `service_role`: only the trigger and the migrations write it.

The trigger `count_rows`, `after insert … for each row`, is on every synced
table but `profiles`, and its argument is the limit
(`synced_triggers.sql`, the one place of the numbers). A new synced table without
it fails `row_counts.test.sql`. It counts every insert, whoever writes, and
refuses only one by `authenticated`: SQLSTATE 23514, `<table>: an account stores
at most <limit> rows`. So the limit holds for `sync_push`, where the row is one
`rejected` row, and for the Data API, where the statement fails; the server's
jobs are not limited. An upsert that updates a stored row and an insert that
does nothing are not counted, so stored rows can always be changed and deleted.

The purge does not write `row_counts`, so it never waits for a counter, and the counters
add no deadlock with a push. An insert
that takes a counter over its limit subtracts the tombstones of that account and
table newer than `counted_at`, one per purged row. So after a purge removes rows,
as many new ones fit. Deleting the account removes its counters
through the cascade.

The trigger keeps the place of the counter it updated in a transaction setting
(`rewizyta.row_count`), so each further row of a push reaches the counter
directly.

### `account_deletions` – audit trail without personal data

| Column | Type | Notes |
|---|---|---|
| `user_id_hash` | `text` PK | Hex `sha256` of the id's text; the id itself is gone. |
| `requested_at` | `timestamptz` not null | When the deletion was asked for: the call, or the day an e-mail request arrived. |
| `completed_at` | `timestamptz` not null | When the deletion ran, the auth user included. |
| `reason` | `text` | Optional, a code and never free text, because free text could carry personal data: the app's choices `no_longer_needed`, `missing_feature`, `too_expensive`, `switched_app`, `other` (checked by `delete-account` too), and `email_request` for the operator's path. A check constraint holds the list; a new code goes there before the app sends it. |

Service role only: RLS enabled and forced, no policy, no grant to `anon` or
`authenticated`. Built in `supabase/schemas/account/` (M5, 2026-12-03),
tested in `supabase/tests/database/account_deletion.test.sql`.

**`delete_account(p_user_id, p_reason, p_requested_at)`** deletes an
account in one transaction. It is `security definer`, because Vault, the hard
delete and the `auth` schema need the owner, and only `service_role` may
execute it. The `delete-account` edge function calls it.

It returns the account's address when this call deleted the account, otherwise
null: a repeat, an unknown id, an account without an address. The address comes
from the `delete` of step 3 itself (`returning`), so of two calls at the same
time only one gets it.

1. It sets every `pending` reminder of the user to `cancelled`.
2. It deletes the Vault secret `pii_key:<user id>`, so no ciphertext of the
   user's left in the live database can be decrypted. A backup taken before
   still holds the key; only its roll-off removes the data (`TRD.md`,
   "Account export and deletion").
3. It deletes the `auth.users` row. That ends every session, and the
   `on delete cascade` on every `user_id` hard-deletes the user's rows in the
   ten synced tables and in GoTrue's own tables.
4. It deletes the user's entries in `auth.audit_log_entries`. An entry goes
   when any string in its payload, at any depth, equals the user's id or
   address, ignoring case; an empty address matches nothing. Those strings are
   `actor_id` and `actor_username` on the user's own events, and
   `traits.user_id` and `traits.user_email` on the admin API's. It runs after
   step 3 so that a login or refresh running meanwhile has committed by then.
5. It deletes the user's rows in `auth.flow_state` (Supabase Auth's sign-in
   records) that hold the id; no foreign key ties them to the user.
6. It inserts the `account_deletions` row (`on conflict do nothing`).

A second run finds nothing to delete and keeps the first record. A row that a
second phone pushes meanwhile waits for the `auth.users` row lock and then
fails its foreign key; if it committed first, the cascade from `auth.users`
removes it. Step 4 scans the whole audit table, which has no index on the
payload; the nightly `purge_deleted()` keeps it to 30 days. Measured
times and the ceiling are in `TRD.md`, "Account export and deletion".

**`delete_account_by_email(p_email, p_requested_at, p_reason)`** is the
operator's path for a request by e-mail (`supabase/README.md`, "Deleting an
account on request"). It finds the user by address, ignoring case and
surrounding spaces, and raises P0002 when no account matches. Then it runs
`delete_account`, with the reason `email_request` unless told otherwise.

Storage holds no objects yet, so nothing is deleted there.

**Reminder jobs** (`pg_cron`, as `postgres`): `send-due-reminders` (`10 1,4 * * *`)
and `send-pending-sms` (`*/5 * * * *`) run `call_reminder_job()`, which posts to the
function named by the job; `check-reminder-jobs` (`30 8 * * *`) runs
`check_reminder_jobs()`; `cron-history-purge` (`40 3 * * *`) deletes
`cron.job_run_details` rows that ended more than 30 days ago. No API role may run
either function (`docs/TRD.md`, "SMS on the server").

`reminder_jobs_status()` (`stable`, `security definer`) returns the newest
`check-reminder-jobs` run of the last 24 hours as fixed text: `ok`, `not set up`
(neither Vault entry), the text `check_reminder_jobs()` raised, or that the job
did not run, failed or has not finished. `anon` may run it, so that
`check-reminder-night.yml` needs no secret of its own; `authenticated` and the
service role may not.

## Personal data, encryption and retention

The technician is the **controller** of the clients' data; we (or the
self-hoster) are the **processor**. Supabase, the SMS gateway and the mail
provider are sub-processors and are listed in the privacy policy with their
DPAs. What that means for the schema:

**Personal data columns.** `clients.name/phone/address_line/town/postal_code/
lat/lng/note/contact_id/email`, `equipment.label/note`, `visits.note`,
`appointments.note`, `reminders.phone/body`, `profiles.owner_name/phone/home_lat/home_lng`,
`waitlist_signups.email`, and for the client portal the sign-in's e-mail and
phone in `auth.users` (`client_links` holds only ids). Nothing else identifies
a person.

**Encryption.**

| Level | What | Status |
|---|---|---|
| Transport | TLS everywhere; the app pins nothing extra. | always |
| At rest, platform | Supabase encrypts disks and backups (AES-256). | always |
| At rest, per user | The synced tables' personal-data columns above (marked **enc** under "Synced tables") are stored as `bytea` produced by `pgp_sym_encrypt` (`cipher-algo=aes256, s2k-mode=1`: the key is 256 random bits, so password stretching would only cost time) with a **per-user data key** kept in Supabase Vault as `pii_key:<user id>`, created by the sign-up trigger. Two `security definer` functions, `pii_encrypt(text) returns bytea` and `pii_decrypt(bytea) returns text`, look up the key for `auth.uid()` only, so a user can never reach another user's key and the key never leaves Postgres. Null stays null; a session without a key raises (SQLSTATE 28000) rather than writing a null; another user's ciphertext raises "Wrong key or corrupt data". `authenticated` may call both, `anon` neither, and the key lookup (`pii_key()`) nobody but the owner. `sync_push`/`sync_pull` call them. Server jobs have no user session, so they name the user: `pii_encrypt_for(p_user_id uuid, p_plain text) returns bytea` and `pii_decrypt_for(p_user_id uuid, p_cipher bytea) returns text`, `security definer`, executable by the service role only, with the same cipher options; a null id, an unknown user or a user without a key raises 28000, whatever the second argument. Their key lookup (`pii_key_for(uuid)`) nobody but the owner may call. They are the path for the reminder job (M6). `portal_overview()` (the client portal) also decrypts without a user session and still needs its own path, added with it. Studio then shows ciphertext. A dump or logical backup holds the ciphertext and, in Vault, the keys, so it is readable wherever the Vault root key is. Dropping a user's key makes their data undecryptable in the live database only: a backup taken before keeps it until the backup rolls off (see "Retention and purge"). Losing the Vault root key loses every user's data, so a self-hoster backs it up with the database. | built (M5); the key is dropped by `delete_account` (account deletion, 2026-12-03) |
| On the phone | SQLite in the app sandbox, always encrypted with SQLCipher (the `sqlite3` package with the hook in the root `pubspec.yaml`), with no setting. The key is 256 random bits, used raw, in the platform keystore (`database.key`). A lost key (a database with no stored key, or one the stored key cannot open) means the file is deleted and the app starts empty: a signed-in user restores everything the server holds, and changes never sent are gone. A keystore that cannot be read deletes nothing. A test (`apps/mobile/test/app/integrations/encrypted_database_test.dart`) reads a committed database from an earlier SQLCipher, so an update that cannot read existing files fails CI. | built (M1) |

**What we do not do: end-to-end encryption.** The server has to read a phone
number and a name to send `Dzień dobry {imie}…` while the phone is off; that is
the product's core promise. A design where only the phone holds the key would
force the phone to pre-render every reminder and would stop reminders after a
long offline period. The per-user key in Vault is the strongest measure that
keeps the promise; it is documented as such in the privacy policy. A
self-hoster who prefers E2EE can run the reminder job on the phone instead
(documented as a "Later" option).

**Retention and purge.**

- A `promo_redemptions` row stays as long as its account and goes with it.
- Soft-deleted rows (`deleted_at` set) are kept for **30 days** after the server
  received the deletion (`server_updated_at`) so every device learns about the deletion, then hard-deleted by the nightly `purge_deleted()`
  (job `purge-deleted`, 03:00 UTC); the id goes to `tombstones`. The phone
  deletes its copies when the sync's `purged` names them and runs no purge of
  its own (`TRD.md`, "Purge"). This and account deletion are the exceptions
  to "nothing is physically deleted". `profiles` goes only with the account.
- `reminders` whose `send_at` is more than **12 months** past are purged by the
  same job, with tombstones (the visit history stays; the message body was
  personal data).
- Supabase Auth's `auth.audit_log_entries` (ids, e-mail addresses, IP
  addresses) older than **30 days** are deleted by the same job.
- `waitlist_signups` rows are deleted 12 months after launch or 30 days after
  unsubscribing, whichever comes first; the unsubscribed e-mail is kept as a
  keyed hash only (`waitlist_opt_outs`), to honour the opt-out. `/prywatnosc/`
  and `/wypisz/` state this to the reader. Both rules are the daily
  `waitlist_purge()`; the 12-month one starts once the owner sets the date in
  `waitlist_launch`.
- `rate_limits` rows (keyed hashes of IP addresses, and for `redeem_promo()` the
  account's id) live for one day; every call to `rate_limit_hit` and the daily
  `waitlist_purge()` delete the older ones.
- `client_links`: an unclaimed invitation is deleted when it expires; a
  claimed link goes with the card (the 30-day purge) or with the portal
  account (its deletion removes the `auth.users` row and the links, nothing
  else, because a portal account owns nothing else).
- Backups roll off after 7 days on Pro; the free tier keeps none, and a
  self-hoster sets their own dump retention. A backup still holds what was
  deleted after it was taken, a deleted account's Vault key included, until
  it rolls off. The privacy policy promises "gone from backups within 30 days".

**A client of the technician asks to be forgotten.** The technician deletes the
client in the app; the soft delete syncs, pending reminders for that client are
cancelled by the same service call, and the purge removes the rows after 30
days. The app has an "export this client" action so the technician can answer
an access request. Undoing the delete does not bring the cancelled reminders
back; the client is reminded again from the next offset on.

**The technician deletes the account** – see `TRD.md`, "Account
export and deletion".

## Sync support in Postgres

- Trigger `set_server_updated_at()` on every synced table, before insert or
  update: `new.server_updated_at = now()`, whatever the payload says. `now()`
  is the transaction's start, so a row can commit with a stamp older than a
  pull that ran meanwhile; `sync_pull`'s `server_now` allows for transactions
  still open (see "The server's side"). A server job that changes a synced row
  (M6's delivery statuses, `paid_until`) bumps `updated_at` too, or the phone's
  LWW ignores the change. `profiles` is the exception to stamping `now()`:
  `redeem_promo()` sets `updated_at` one microsecond past the row's own value,
  so the phone takes the row, while a profile edit still waiting there stays
  newer and is applied. That holds with the phone clock behind the row too,
  because such an edit is stamped a whole millisecond past it, later than the
  server's one-microsecond bump. One limit: after that edit is pushed,
  the server's row and the phone's carry the same stamp, so the pull skips it
  until the next change (the app has `paid_until` from the function's answer).
  The trigger also refuses a row over 20 kB (20,480 bytes, `pg_column_size` of
  the whole row, personal data as ciphertext) that `authenticated` writes:
  23514, `the row is larger than 20 kB`. Through `sync_push` it is one
  `rejected` row and the others are stored. A deletion always goes through: when
  an update over the limit sets `deleted_at`, only `deleted_at` and `updated_at`
  are taken and the stored row keeps the rest. The server's own writes pass,
  whatever the size; `create_due_reminders()` cuts a text at 4,000 characters, so
  its rows fit too.
- A row purged by the nightly `purge_deleted()` leaves its id in `tombstones`.
  `sync_push` refuses a tombstoned id and both RPCs return such ids under
  `purged`, so the phone deletes its copy (the wire contract below). Older
  builds ignore the key.
- With the client portal: `sync_push` ignores `client_links` (server-written);
  `sync_pull` returns it like any other table.

### The wire contract

Synced tables: profiles, trades, service_types, clients, equipment, appointments, visits,
visit_items, devices, reminders. A row on the wire is the repository DTO's JSON
(`packages/rewizyta_repositories/lib/src/**/dto/*_dto.dart`, keys = Postgres column names):
timestamps ISO-8601 UTC text, calendar dates `YYYY-MM-DD`, money integer grosze, phone E.164,
enums snake_case text. Personal-data values travel as plain JSON strings and numbers. The server
encrypts them on push (`pii_encrypt`) and decrypts them on pull (`pii_decrypt`); the phone never
sees ciphertext. Readers ignore unknown keys, in rows and in the response objects, so a new
key never breaks an older build (`purged` was added this way, M5, 2026-12-03).

### `sync_push(changes jsonb) returns jsonb`

Request: `{"<table>": [<row>, ...], ...}`. Only the tables that have changes are present.

- `user_id` in a row is ignored and forced to `auth.uid()`.
- Upsert on `id` with last-write-wins: the incoming row is applied only when
  `incoming.updated_at > existing.updated_at`. An equal `updated_at` is the same write: it is
  acknowledged and nothing is returned.
- `profiles` has no `id`. It is keyed by `user_id`, the caller's row is always there (created
  at sign-up), and it is applied as an UPDATE of the settings columns only, under the same LWW
  rule. The server-owned columns (`paid_until`, `sms_balance`, `sms_sender_name`, `deleted_at`)
  are never taken from the phone.
- `reminders` follow the phone-write rules under "`reminders`" (`reminders_check_phone_write`): a
  change the trigger refuses comes back as `stale`.
- Each row is handled on its own: one bad row never fails the call. FKs are checked row by row
  (`set constraints all immediate`) and the tables are applied parents first, so the rows of one
  call may arrive in any order, but every parent must be on the server or in the same call. A
  row whose parent is in neither is `rejected` 23503 on its own.

Response:

```json
{
  "stale":    {"<table>": [<server row>, ...]},
  "rejected": {"<table>": [{"id": "<uuid>", "code": "<sqlstate>", "message": "<text>"}, ...]},
  "purged":   {"<table>": ["<id>", ...]}
}
```

- `stale`: the server's current version of every row that lost LWW or was refused, in the same
  shape as a pulled row. The phone stores it, without writing an outbox entry.
- `rejected`: a row that raised (a check or unique violation, a newer enum value, an RLS
  violation such as an id that belongs to another account). It is NEVER echoed with another
  user's data.
- `purged`: the id of every row sent whose id is in the caller's `tombstones`: the server
  purged it (see `sync_pull`'s `purged` for what the phone does). Nothing of the row is written,
  whatever its `updated_at`, and the id never also appears in `stale` or `rejected`. `profiles`
  is never purged.
- Every key is always present; only the tables with entries appear inside it, so `{}` means none.
- Acknowledgement: a 2xx return acknowledges every row the phone sent. Applied, stale and purged
  rows are done. Rejected rows stay in the outbox with `attempts`/`last_error` and do not block
  the rest. A non-2xx response or a thrown error acknowledges nothing and records nothing.
- A new row whose parent was purged (created offline under it) is `rejected` 23503 until the
  phone applies the parent's purge, which deletes the row locally with its parent.

### `sync_pull(since timestamptz) returns jsonb`

Request: `since` is the `server_now` stored from the last successful pull, or null on a phone's
first pull (everything).
Response:

```json
{
  "server_now": "<ISO-8601 UTC>",
  "changes":    {"<table>": [<row>, ...]},
  "purged":     {"<table>": ["<id>", ...]}
}
```

- `changes` holds every row of the caller's with `server_updated_at > since`, soft-deleted rows
  included, personal data decrypted. A `profiles` row carries `user_id` and no `id`.
- `purged` holds the id of every row of the caller's that the server has physically deleted
  (`tombstones.purged_at > since`): a deletion received more than 30 days ago, a reminder past its
  12-month retention, or a row that went with a purged parent (every cascaded child is listed by
  its own id). Only tables with ids appear; `{}` when none. With `since = null` it is always
  `{}`: a first pull assumes the phone holds no synced rows yet, so there is nothing to delete.
  `changes` and `purged` come from one snapshot, so an id is never in both.
- **What the phone does with `purged`**, from either RPC: it hard-deletes each listed row
  whatever its local `updated_at` (a purge is final), lets its local foreign keys take the
  children (cascade) and clear the optional links (set null) as the server's did, and drops the
  outbox entry of every row it deleted. An id it does not hold is skipped. For a pull this runs
  in the transaction that applies `changes`, after them and before `server_now` is stored.
  - A row whose link its foreign key cleared (set null) gets its pending outbox entry rewritten
    from the row as it now stands; the old payload still names the purged row and would be
    `rejected` 23503 on every retry.
  - `equipment.service_type_id` has no delete action, here or on the phone. The server purges a
    service type only once no equipment points at it, but a phone may have created equipment
    on it offline. That phone recreates the type (decided by the owner, 2026-12-03): a live copy
    (`deleted_at` null) under the id UUID v5(namespace = the purged id, name = `recreated`), so
    two phones recreating the same type converge on one row; `template_key` null, so the copy
    never collides with a default the user has re-added (`name` takes the catalogue's label when
    it was null); every other column kept. Every local equipment row on the purged type, deleted
    or not, is re-pointed to the copy, and the copy and those rows go to the outbox; then the
    purged type is deleted.
  - A null `since` assumes the phone holds no synced rows: a phone that clears its cursor clears
    its tables with it.
  - A default-catalogue row that the user deliberately adds again after its purge takes a fresh
    v4 id: its v5 id stays tombstoned, and would come back `purged`.
  - The phone's own `devices` row coming back `purged` (it was soft-deleted for a month) makes
    the phone mint a new `sync_state.device_id` and register again.
- `server_now` must never let a later pull skip a row committed by a transaction that was still
  open when this pull ran (`server_updated_at` is the writer's transaction start time). The
  server may hand back an earlier `server_now`. Overlap is harmless, because the phone applies a
  pulled row only when `incoming.updated_at > local.updated_at`.
- No paging. A first pull is one response (ceiling: a few MB for a large account; add paging when
  that is measured to hurt).

Both functions run as `security invoker`, so RLS applies inside them. They are granted to
`authenticated` only.

### Ids of default-catalogue rows

Decided by the owner on 2026-12-03.
A trade or service type copied from the default catalogue gets the id
`UUID v5(namespace = the user's id, name = template_key)`, so two phones that seed the same
account produce the same ids and converge under LWW. A build with no backend (local mode, no
user id) keeps random v4 ids. A `(user_id, template_key)` unique violation that still occurs is
an ordinary `rejected` row.

A default that is new on the phone gets `updated_at` = `1970-01-01T00:00:00Z` (`created_at` stays
the time of the copy), so a late copy never replaces a row the user has edited on another phone:
the edit is newer and comes back as `stale`. A restored soft-deleted default is stamped later than
its deletion instead.

### The server's side

Built in `supabase/schemas/synced/synced_functions.sql` (M5, 2026-12-03); the
grants are in `synced_security.sql`, the tests in
`supabase/tests/database/sync.test.sql`.

**`sync_push`** walks a fixed list of tables, parents first (trades,
service_types, clients, equipment, appointments, visits, visit_items,
reminders, devices, profiles); a table name is never taken from the request,
and an unknown key is ignored. It first takes an advisory lock on the account
(`pg_advisory_xact_lock`), so the pushes of one account run one after the other
and two cannot wait for each other's rows and `row_counts` counters. Then it runs `set constraints all immediate`,
so a foreign key is checked at the end of each row's statement rather than at
commit: a row whose parent is neither on the server nor earlier in the call is
a `rejected` 23503 on its own, instead of a commit that fails the whole call on
every retry; this is how the contract's "rows may arrive in any order" holds
without deferring to commit. It ends with `set constraints all deferred`. Each row runs in its
own `begin … exception` block (a savepoint):

1. `user_id` is set to `auth.uid()`.
2. The caller's existing row is read and locked (`for no key update`), by `id`,
   or by `user_id` for `profiles`. RLS hides another account's row, so its id
   reads as new and the insert fails on the primary key (23505) whatever the
   pushed `updated_at` is: the answer says nothing about the other row, not
   even its clock.
   - No row, and the id is in the caller's `tombstones`: the id goes to
     `purged` and nothing else happens, whatever the row holds. The check
     comes after the lock, so a purge that held the row has committed and
     this statement sees its tombstone; a push that locked first is applied,
     and the purge then re-reads the row and skips it if it is no longer old
     and deleted. Another account's tombstone is invisible (RLS), so that id
     reads as new: nothing is told.
   - A row without `updated_at` is then rejected (23502).
3. Not found: insert. Found and the pushed row is newer: update. Equal: nothing.
   Older, or a reminder update that `reminders_check_phone_write()` refuses
   (42501: the server's copy is no longer `pending`, the new status is not
   `pending` or `cancelled`, `kind` changes, or an automatic reminder changes
   in anything but `status`, `updated_at` and `deleted_at`): the server's row
   goes to `stale`. A new reminder the phone may not create has no server row,
   so it is `rejected` (42501).
4. A written row is first encrypted: every `bytea` column of a synced table
   holds `pii_encrypt` ciphertext, so the value of each one present goes
   through `pii_encrypt`; `lat`, `lng`, `home_lat` and `home_lng` are checked
   as `double precision` and stored as its text.
5. Only the columns present in the row that the caller holds an INSERT or
   UPDATE grant on are written, never `server_updated_at`. The grants are the
   list: `profiles` gets its settings and never `paid_until`, `sms_balance`,
   `sms_sender_name`, `deleted_at` or `created_at`, and `reminders` never its
   delivery columns. A key the row leaves out keeps the server's value (or the
   default, for a new row), so a column added later does not break the
   previous build; an explicit null clears it.
6. An error rolls back that row only and adds `{id, code, message}` to
   `rejected`: `id` is the row's `id` as sent (or the caller's user id for
   `profiles`), `message` is SQLERRM, never the DETAIL that would quote values.

**`sync_pull`** reads the watermark, then all ten tables in one statement, so
in one snapshot (a push that commits midway cannot hand the phone a child
without its parent), with `since is null or server_updated_at > since` (RLS
keeps it to the caller's rows), and returns every table under `changes`, `[]`
when nothing changed. The same statement reads the caller's tombstones with
`purged_at > since` into `purged` (`{}` for a null `since`), so a purge that
commits midway cannot put an id in both.
Rows are `to_jsonb` of the stored row through `sync_decrypt(table, row)`: every
`bytea` column decrypted, the four coordinates as numbers, `server_updated_at`
left out. `sync_push`'s `stale` rows go through the same function, so they
have the pulled shape.

**Formats on the wire**, beyond the contract: both functions run with
`timezone = UTC`, so timestamps (and `server_now`) read
`2026-12-03T10:00:00.123456+00:00`; `work_start` and `work_end` read `HH:MM:SS`
and accept `HH:MM`; `reminder_offsets_days` is a JSON array of integers; dates
are `YYYY-MM-DD`. A first pull sends `{"since": null}`: PostgREST finds no
`sync_pull` for an empty body (404, PGRST202).

**`server_now`** is `sync_watermark()`: the earliest `xact_start` in
`pg_stat_activity` for this database, less 5 seconds. A row is stamped with its
writer's transaction start (`now()`), which is that transaction's `xact_start`.
Why no later pull skips a row:

- `sync_pull` reads the watermark before any table. It is VOLATILE and refuses
  anything but read committed (0A000), so the table read takes its snapshot
  after the watermark.
- Take a row that the table read cannot see. Its writer W had not committed
  when that snapshot was taken. If W started after the watermark read, its
  stamp is later than the pull's own start, which is at or after `server_now`.
  Otherwise W was open at the watermark read, so its `xact_start` was in
  `pg_stat_activity` (Postgres clears it only after the commit is visible to
  new snapshots: `CommitTransaction` in `xact.c` calls
  `ProcArrayEndTransaction` first) and `server_now` is 5 s before it.
- Either way the stamp is later than `server_now`, and the next pull (`>`) gets
  the row.
- A tombstone is the same: its `purged_at` is the purge transaction's `now()`,
  and `pg_cron` runs the job in an ordinary backend of this database, whose
  `xact_start` `pg_stat_activity` shows (checked locally, 2026-12-03). So a pull
  that cannot see a tombstone yet hands back a `server_now` before it.
- The one gap is inside Postgres: a backend fixes `now()` when a statement
  arrives and publishes `xact_start` a few instructions later, in
  `StartTransaction`. The 5 s margin covers it, and a small step back of the
  server clock.
- The ceiling: a transaction left open anywhere in the database holds
  `server_now` back, so pulls overlap until it ends. Overlap is harmless.
  Prepared transactions would escape the watermark; they are off
  (`max_prepared_transactions = 0` in the local stack; check a hosted project
  before relying on it).
- `pg_stat_activity` shows other sessions' `xact_start` only to members of
  `pg_read_all_stats`, so `sync_watermark()` is `security definer` (owner
  `postgres`, which holds it in the local stack; check hosted projects with
  `select pg_has_role('postgres', 'pg_read_all_stats', 'usage')`) and raises
  42501 when its owner lacks it, rather than return a time that would skip
  rows. It reads no user data.

Checked by hand on 2026-12-03 with two sessions: a pull taken while a push was
still open did not see the pushed client; the next pull from its `server_now`
returned it, where a cursor at the first pull's own time returned nothing.

**Size.** Measured locally (2026-12-03) as `authenticated` under its 8 s
`statement_timeout`: a first push of 12,000 rows (1,500 clients with their
equipment, visits, visit items, appointments and reminders; 3.4 MB) took
2.5 to 3 s, and the pull of the same account 1.1 s (4.6 MB). A push of up to 2,000
rows stays well inside the timeout on a slower hosted CPU; the phone sends its
outbox in batches of 500 (`TRD.md`, "Push"). Each written row is a savepoint, and past
64 in one transaction Postgres spills subtransaction ids to `pg_subtrans`,
which slows other sessions' snapshots while the push runs; lower the batch if
many accounts push at once.

## Due dates

```
next_due_at = add_months(last_visit_at, service_type.cycle_months)
```

`add_months` clamps to the last day of the month (31 Jan + 1 month = 28/29 Feb).
Recompute the two cached columns on `equipment` whenever:

- a `visit_items` row is inserted, deleted or its visit's `done_at` changes;
- `equipment.service_type_id` changes;
- `service_types.cycle_months` changes (recompute all equipment of that type;
  each user's own row, so editing a default never touches another user).

The app does this inside the writing transaction: `VisitsService`,
`EquipmentService` and `CatalogService.saveServiceType` in `rewizyta_services`, which
save an equipment row only when a cache actually changed. The server does
not recompute; it trusts the synced caches, which is fine because only the
phone writes visits. If server-side writes ever appear (multi-technician), move
the rule into a Postgres trigger and drop it from the app.

Due-list buckets: `overdue` (`next_due_at < today`), `soon` (within 60 days),
`later`, and `unknown` (`next_due_at is null`).

## Migrations

- `supabase/schemas/` is what is deployed today, one file per area and kind;
  this document describes the target, including tables not built yet.
- Files under `supabase/migrations/` named `YYYYMMDDHHMMSS_<what>.sql`, applied
  in order by `supabase db reset` / `supabase db push`, and generated from
  `supabase/schemas/` (see `supabase/README.md`, "Changing the schema").
- A table's DDL, RLS, policies, indexes and triggers live in the same file.
- Local drift schema versions track the same changes; bump `schemaVersion` and
  add a migration step in `AppDatabase` in the same PR as the SQL file.
- Until the first app release no phone has a database to upgrade, so drift
  schema version 1 is edited in place. Before that release, snapshot it with
  `dart run drift_dev make-migrations` (schema files and generated migration
  tests are committed); from then on every local change bumps `schemaVersion`.
- Never edit an applied migration; add a new one.
