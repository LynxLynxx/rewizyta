# Rewizyta – Technical requirements (TRD)

## Contents

- [Goals](#goals)
- [Overview](#overview)
- [Components](#components)
- [The app](#the-app)
  - [Packages and layers](#packages-and-layers)
  - [State and data flow](#state-and-data-flow)
  - [Trades and service types](#trades-and-service-types)
  - [Due dates](#due-dates)
  - [Day planning](#day-planning)
  - [Third-party adapters](#third-party-adapters)
- [Offline-first sync](#offline-first-sync)
  - [Principles](#principles)
  - [Outbox](#outbox)
  - [Push](#push)
  - [Pull](#pull)
  - [Purge](#purge)
  - [Triggers](#triggers)
  - [Why this is enough](#why-this-is-enough)
- [SMS on the server](#sms-on-the-server)
- [Billing](#billing)
- [E-mail: auth, waitlist and unsubscribe](#e-mail-auth-waitlist-and-unsubscribe)
- [Account export and deletion](#account-export-and-deletion)
- [Messaging: start free, swap by config](#messaging-start-free-swap-by-config)
- [Hosting and the free-tier pause](#hosting-and-the-free-tier-pause)
- [Environments and deployment](#environments-and-deployment)
- [EU stance](#eu-stance)
- [Websites](#websites)
- [Client portal](#client-portal)
- [Open source and self-hosting](#open-source-and-self-hosting)
- [Platform notes](#platform-notes)
- [Decisions log](#decisions-log)

## Goals

1. **Works without signal.** Every screen and every write works offline. The
   phone's database is the source of truth; the server is a backup and a relay.
2. **Reminders go out anyway.** SMS are sent by the server on a schedule, so a phone
   that is off, flat or out of coverage does not lose a client.
3. **One phone, one person.** Single user per account for MVP. This keeps sync
   conflict handling trivial (last write wins).
4. **Self-hostable in one command.** Open source; the backend is a Supabase project
   that runs locally with `supabase start` and has no vendor-specific pieces
   beyond Postgres, Auth, Storage and edge functions.
5. **Cheap.** No server per request for the websites (static Jaspr), no paid
   routing API, SMS as the only per-use cost.
6. **Compliant by design, EU by default.** EU hosting for every service that
   holds user data, RLS on every table, export and deletion of an account's
   data, no tracking on the websites.

## Overview

```
 Phone (Android first)                              Supabase project (EU, Frankfurt)
 ┌───────────────────────────────────┐              ┌────────────────────────────────────────────┐
 │ Flutter app                       │              │ Postgres                                    │
 │  pages ◄─ cubits ◄─ services ◄─┐  │   push       │   profiles, trades, service_types, clients, │
 │  writes ─► repositories ───────┼──┼─────────────►│   equipment, visits, visit_items,           │
 │            (drift + outbox)    │  │              │   appointments, reminders, devices,         │
 │  SyncService ◄─── pull since ──┼──┼──────────────│   waitlist_signups                          │
 │  (on start, on connectivity,   │  │   sync_pull  │   RLS: user_id = auth.uid() on every table  │
 │   after each write, workmanager)  │              │                                             │
 └───────────────────────────────────┘              │ Auth (email, SMTP via EU provider)          │
                                                    │                                             │
                                                    │ pg_cron ─► SQL                              │
                                                    │   02:30Z waitlist_purge()    (retention)    │
                                                    │   03:00Z purge_deleted()     (retention)    │
                                                    │                                             │
                                                    │ pg_cron ─► Edge functions                   │
                                                    │   01:10Z, 04:10Z send-due-reminders         │
                                                    │   */5min         send-pending-sms           │
                                                    │   http   sms-webhook         (delivery)     │
                                                    │   http   waitlist-signup, waitlist-confirm, │
                                                    │          waitlist-unsubscribe, redeem-promo,│
                                                    │          waitlist-launch-mail               │
                                                    └───────────────┬────────────────────────────┘
                                                                    │ HTTPS
                                            SMS gateway (SMSAPI / SerwerSMS, PL)   E-mail (Scaleway TEM / Brevo, FR)
                                                                    │
                                                              client's phone

 apps/website (waitlist until launch)  ── jaspr build ──► static HTML ──► Cloudflare Workers (rewizyta.rsapps.org)
```

## Components

| Part | Tech | Responsibility |
|---|---|---|
| `apps/mobile` + `packages/rewizyta_*` | Flutter 3.50, flutter_bloc, Equatable, get_it, go_router (+ go_router_builder), drift, supabase_flutter, connectivity_plus, url_launcher, flutter_contacts (M2), geocoding (M4), workmanager (M5) | The product. Reads only from the local DB; syncs in the background. |
| `supabase/migrations` | SQL | Schema, RLS, indexes, triggers, `sync_push`/`sync_pull` RPCs, `keepalive()`, cron schedules. |
| `supabase/functions` | Deno / TypeScript | `send-due-reminders`, `send-pending-sms`, `sms-webhook`, `waitlist-signup`, `waitlist-confirm`, `waitlist-unsubscribe`, `waitlist-launch-mail`, `export-account`, `delete-account`, `redeem-promo`, `verify-purchase`. Gateways behind adapter interfaces. |
| Supabase Auth | e-mail + password; sign-up confirmation and password reset by a 6-digit code typed into the app (no magic link, no deep links); custom SMTP (Brevo) | One account per technician. The JWT `sub` is the `user_id` on every row. |
| `apps/website` | Jaspr 0.23 static, jaspr_router | The one site. Until launch: the waitlist page with the sign-up form, `/potwierdz/`, `/wypisz/`, privacy notice (Polish). After launch: the information and support pages the store listings link to (about and pricing, support, privacy policy, account deletion, terms), PL + EN. Never a web version of the app. |
| CI | GitHub Actions | Format, analyse, layering audit, test the workspace; format, analyse, test and build the site; keepalive ping for the free-tier project. |

## The app

### Packages and layers

Layer-first Melos monorepo, the same shape as Bodyspace and Catalyst Voices.
Dependencies point strictly down; the pubspecs enforce most of it and
`tool/check_layering.sh` (`melos run layering`) catches the transitive cases.

```
apps/mobile                 bootstrap, AppConfig, Dependencies (DI), router, pages, handlers
   ├─► rewizyta_widgets     theme and the widgets two or more screens use (over view_models only)
   ├─► rewizyta_blocs       cubits + states, side-channel mixins, AppBlocObserver
   │      ├─► rewizyta_services      ClientsService…, observers, sync managers,
   │      │      │                   AnalyticsService / ReportingService / PushNotificationsService
   │      │      └─► rewizyta_repositories   drift AppDatabase, tables, outbox, DTOs, repositories
   │      │             └─► rewizyta_models   Client, Equipment…, typed exceptions, nextDue()
   │      └─► rewizyta_view_models  ClientListItemViewModel…, formatters, LocalizedException
   │             └─► rewizyta_localization   app_pl.arb → AppLocalizations, context.l10n
   └─► rewizyta_shared      DependencyProvider (get_it), Optional
```

| Layer | Owns | Never |
|---|---|---|
| models | entities (`with Equatable`), value objects, typed exceptions, enums, pure rules | JSON, Flutter, I/O |
| repositories | drift tables and queries, DTOs (json_serializable) for sync payloads, DTO ↔ model and row ↔ model mapping, the outbox write | caching policy, orchestration, validation |
| services | validation, ids and timestamps, orchestration across repositories, shared state (observers), sync managers, adapter interfaces | Flutter types, presentation formatting |
| blocs | one state class per screen, cubit methods as the screen's API, domain → view model mapping, error wrapping | widgets, direct data access |
| view_models | UI-shaped data, presentation enums, formatters (dates, phones, plurals), `LocalizedException` | business logic |
| widgets | the theme and the widgets two or more screens use | cubits, services, repositories |
| app | pages, routing, DI wiring, vendor SDK integrations | business logic, direct service calls from widgets |

The first vertical slice (`Client`) exists in every layer and is the template
for the rest: `packages/rewizyta_models/lib/src/client/`,
`packages/rewizyta_repositories/lib/src/client/`,
`packages/rewizyta_services/lib/src/client/`,
`packages/rewizyta_blocs/lib/src/clients/`,
`packages/rewizyta_view_models/lib/src/client/`, `apps/mobile/lib/pages/clients/`.

### State and data flow

- **Reads:** a cubit calls `service.watchX()` in `init()`, which is a drift
  stream from the repository. The cubit maps rows to view models and emits;
  the screen rebuilds when the row changes, whether the change came from the
  user or from a pull. There is no "loading from network" state anywhere.
- **Writes:** a service validates, stamps `id`/`updated_at`, and calls the
  repositories inside one `TransactionRunner.run`: (1) upserts the row(s),
  (2) recomputes any cached values (`equipment.next_due_at`); every repository
  write (3) appends its `outbox` row in the same transaction. The new outbox
  row wakes `SyncService`, which syncs 2 s after the last write (see
  "Offline-first sync", "Triggers") and retries later if offline.
- **Errors:** repositories throw typed exceptions from `rewizyta_models`; the
  cubit wraps them with `LocalizedException.create` and pushes them through
  `emitError`; the page's `ErrorHandlerStateMixin` shows a snackbar. Unknown
  errors are logged and reported, not shown. Field validation is state.
- **One-off effects** (navigate, toast) go through `emitSignal` and
  `SignalHandlerStateMixin`.
- **DI:** `Dependencies.init()` registers everything bottom-up in tiers;
  `bootstrap()` is the single start-up path (config → Supabase → DI →
  reporting → error handlers → `Bloc.observer` → `runApp`).

### Trades and service types

Defaults are data the user owns, not global tables. `rewizyta_models` ships the
default catalogue as the `TradeTemplate` and `ServiceTypeTemplate` enums: trades
(`chimney`, `gas`, `boiler`, …) each with default service types and their cycles in months. Rows store the enum and no name; the UI localizes it from
`app_pl.arb` until the user renames the row.
During onboarding the user picks one or more trades; the app copies those
service types into the user's own `service_types` rows and the trade into
`trades`, both stamped with `template_key` so "restore defaults" and
de-duplication work. From then on everything is per user: rename, change the
cycle, archive, add a service type, add a whole custom trade. Equipment points
at the user's row, so two technicians can have different cycles for the same
template. Self-hosters change the defaults in `default_catalog.dart` and the ARB file,
then run `deno task catalog:names` in `supabase/`.

The server has no l10n, yet the SMS `{usluga}` placeholder (and later e-mails
and the client portal) must name a default whose `name` is null. It reads a
copy of the Polish names in `functions/_shared/catalog/default_names.ts`,
generated from `app_pl.arb` and `default_catalog.dart`, and CI fails when the
copy is stale (`BACKEND_SCHEMA.md`, "service_types"; decided 2026-12-04).

### Due dates

`next_due = last_visit_at + cycle_months` (calendar months; a 31 January plus one
month becomes 28/29 February; `nextDue()` in `rewizyta_models`). Equipment with
no visit yet is "due now" and shown in its own bucket so the technician enters
the last real date. The value is cached on `equipment` for sorting and for the
server job, and recomputed by the services that change visits, visit items,
equipment or a service type's cycle.

### Day planning

Planning is on the phone, from the profile's settings, with no paid API:

- **Settings (per user, synced on `profiles`):** working hours, slots per
  day, slot length, home location, travel speed (km/h) and route mode. The
  defaults suit a chimney sweep (8 slots of 60 minutes, 40 km/h); a boiler
  technician sets 4 slots of 120 minutes. The planner reads them from the
  phone's copy of the profile (`PlannerSettings.fromProfile`; `work_start`
  and `work_end` arrive as `time` text and become minutes), and uses the
  schema defaults while there is none (no backend, or before the first
  pull). A pulled change re-plans an open Dziś or booking sheet. A new
  booking takes the slot length current when it is made, a moved one keeps
  its own, so bookings made before the first pull keep 60 minutes.
  Ustawienia edits them (2026-12-09; the home 2026-12-14: a typed address
  geocoded once through `ProfileService.locateHome`, Poland's bounding box as
  for clients, and only the coordinates kept). There is no route-mode setting
  (dropped 2026-12-14): Dziś never reorders on its own, a drag writes
  `route_position` and "Ułóż trasę najkrócej" overwrites it on demand, which
  covers both modes below.
- **Capacity.** A day has `slots_per_day` slots, taken by planned, done and
  no-show appointments (cancelled ones neither take a slot nor appear); booking
  shows how many are left and refuses (with an override) when the day is full
  or when the estimated travel plus visits no longer fits between `work_start`
  and `work_end`. Booking (`freeSlots`, `AppointmentsService.book`) offers the hours of the
  working-hours grid (steps of `slot_minutes`) that
  overlap no planned, done or no-show appointment, leaves out today's hours
  that have passed and offers none on a full day. The override for a full or
  overlong day is not built yet. Slots left go negative on an overbooked day. The fit check
  counts the way home and only the legs whose both ends have coordinates.
- **Distance.** Between two stops the planner uses the straight-line
  (haversine) distance from `clients.lat/lng`, multiplied by a road factor
  (1.3) and divided by `travel_speed_kmh`. It is an estimate for ordering and
  fit, not a promise; the technician sees "~12 km, ~20 min" between stops.
- **Order.** `nearest_neighbour` walks the day's stops in start order (then
  id). A pinned stop (`is_time_fixed`, or already done or no-show) stays at its
  place in that order; every other place takes the flexible stop nearest to
  the last known location, starting from home, or without a home from the
  earliest stop with coordinates. Stops without coordinates count as
  infinitely far, so they come last; ties go to the earlier start, then the
  lower id. Greedy, with no lookahead. The result is written to `appointments.route_position` (0-based
  per local day), only for rows whose position changes and nothing when the
  order would not change. `manual` mode keeps the technician's drag-and-drop
  order and only shows the distances. "Optimise" can always be re-run; it
  never moves a fixed appointment. The phone does not read `route_mode`
  (the setting was dropped on 2026-12-14): Dziś behaves as `manual` plus the
  button: nothing reorders on its own, a drag writes the order, and "Ułóż
  trasę najkrócej" runs `nearest_neighbour` on demand.
- **Geocoding.** `ClientsService.locateClients()` gives clients their
  `lat`/`lng` through `GeocodingService`: the phone's own geocoder (Google's
  on Android, Apple's on iOS, through the `geocoding` plugin), no paid API
  and no account (see "Open source and self-hosting"). It runs in the
  background, never awaited: after a client form save, when Dziś opens and on
  every resume; one run at a time, re-reading until no client is left with an
  address and no coordinates. Only the address goes to the geocoder
  (`ul. Polna 3, 37-100 Łańcut`, no country: with ", Polska" an address
  it can't find comes back as the middle of Poland), never the name, phone or note. A
  result outside Poland's bounding box counts as not found; a not-found
  client and address is skipped for the session (a new address or a restart
  retries); an unavailable geocoder (offline, none on the device, a 10 s
  timeout; iOS reports a plain no-match this way too) skips that client for
  the run and the next trigger retries it. The coordinates are written as an
  ordinary edit (bumped `updated_at`, synced), re-read and written in one
  transaction, only if the client is still live, unlocated and at the same
  address. Dziś shows the
  day's km (`DayPlan.routeKm`) only when every stop is located and there is
  a leg; without a home the first stop has no leg.
- **Proposals.** When booking a due client, the planner suggests the days in
  the next two weeks with a free slot whose existing stops are closest to
  the client, so the technician clusters a village on one day. Exactly
  (`proposeDays`): the 14 days from today; a day qualifies when `freeSlots`
  leaves it an hour after now and it has at least one located stop of another
  client. The client's own stops are never a stop to be near (its open
  booking, or a visit there already done or missed, would win at 0 km); they
  still take their slot, except the open booking, which is being moved. A
  day's distance is the `roadKm` to its nearest located stop of another client
  (done and no-show stops count); nearest first, ties to the earlier day, at
  most three. A client without coordinates gets none, and so does an empty
  day, also with a home (proposals from home are not built). The sheet opens
  without waiting for them.
- **Directions.** Dojazd hands the client's address, and only the address, to
  the phone's maps app: `geo:0,0?q=…` on Android (the user picks the app),
  Apple Maps' `daddr` on iOS; no routing API.
- The rules live in `rewizyta_models` like `nextDue` (`roadKm`, `DayPlan`),
  reading and persisting in `DayPlanService` (`rewizyta_services`), with unit
  tests on synthetic coordinates; the cubit only renders the plan.

### Third-party adapters

Every SDK sits behind an interface in `rewizyta_services` with a no-op
implementation, so the domain and the tests never see a vendor and a
self-hoster can build without any account:

| Interface | Vendor (EU) | Alternative | Where the vendor code goes |
|---|---|---|---|
| `ReportingService` | PostHog error tracking, EU cloud (Frankfurt) | self-hosted PostHog, or none (leave the key empty) | `apps/mobile/lib/app/integrations/posthog_reporting_service.dart` |
| `AnalyticsService` | PostHog EU cloud (Frankfurt) | none (leave the key empty) | `…/posthog_analytics_service.dart` |
| `PushNotificationsService` | FCM (Google) – the only reliable Android delivery | UnifiedPush / ntfy for the self-hosted build | `…/fcm_push_notifications_service.dart` |
| `GeocodingService` | the platform geocoder (Google on Android, Apple on iOS); no key | none (`NoopGeocodingService` finds nothing) | `…/platform_geocoding_service.dart` |
| `CallerCardRoleService` | Android's call-screening role (platform API, no key) | none (`NoopCallerCardRoleService`: the first run has no caller card step) | `…/android_caller_card_role_service.dart` |

`AppConfig` reads the keys from `--dart-define-from-file`; an empty key (for PostHog,
also an empty host) selects the no-op in `Dependencies._registerReporting()`. The global `AppBlocObserver`
and the Flutter error handlers forward to `ReportingService` in every build
mode. Push tokens are uploaded to `devices` and used only by edge functions
(e.g. "your SMS balance is low", "3 clients due this week"); the app never
addresses another device.

Error reports go to PostHog (2026-12-29, instead of Sentry: PostHog is planned
for analytics anyway, so there is one vendor, one key and one entry in the
privacy policy). They go out without asking the user; analytics wait for consent,
so without it the app sends errors and nothing else. A report is an
`$exception` event holding the types and stack traces of the error and of its
causes, `reason`, `fatal`, the app's own log lines (for a skipped sync row: its
table and error type, never its id), custom keys the app sets, the app's name, id, version
and build, the system's name and version, the device's manufacturer, model and
type, the SDK's name and version, a random installation id, the event's id and
time, and the SDK's own `$sdk_debug_*` session and queue counters. It never
holds an error's message text, a name, phone number or address, the name the
user gave the phone, a screen, a recording, a user account or a person profile:
`beforeSend` keeps a list of allowed properties and drops every other event.
The native SDKs capture no errors of their own. PostHog sees the sender's IP
address on the connection; GeoIP lookup is off, and the project keeps "Discard
client IP data" on. The native SDK also fetches the project's
configuration (`/array/<project key>/config`), a request with no identifier that
it offers no switch for, made at start and again after a failed try.

An analytics event (`PosthogAnalyticsService`) leaves only for a signed-in
account that agreed. It holds the event's name, the properties the caller gave
(their keys never start with `$`), the screen's name on a `$screen` event, the
app's name, id, version and build, the system's name and version, the device
type, the SDK's name and version, the event's id and time, the account id as
`distinctId`, and `process_person_profile: true`, so that deleting the PostHog
person deletes its events too. It holds no user property, session or device id,
locale, time zone, or device maker or model. The SDK's `identify`, opt-out and
`reset` are never called: they would put the account id on later error reports,
or stop them. Error reports therefore do not depend on the answer: they are the
same before consent, with it and after a withdrawal.

The app records three product events, each every time it happens; PostHog
finds the first one of an account over all its phones (a mark on the phone would
be wrong on a second one):

| Event | When | Property | Recorded in |
|---|---|---|---|
| `client_added` | a new client was saved, or an import added at least one (one event per import) | none | `ClientsServiceImpl` |
| `visit_recorded` | a new visit was recorded; not an edit, a deletion, an undo or the last visit typed in the client form | none | `VisitsServiceImpl` |
| `app_opened` | the app is on the screen, at most once per calendar day of the phone while it runs (a restart may add one) | `reminder_sent`: true when any reminder on the phone is sent or delivered; left out when they cannot be read, or while they are still another account's | `UsageServiceImpl` |

A property never holds data of a person: no name, phone number, address,
e-mail, text, price, date, count or row id. An event is recorded after its
transaction commits, is never awaited and never fails the save. Without consent
it is dropped, not kept for later. `app_opened` alone waits: it goes out once the
answer is yes, also during the first run, and a new account on the same day gets
its own. Only `bootstrap` starts `UsageService`, so the background sync and the
caller card record nothing.

How each question is read:

- first client and first visit: a funnel from the first `app_opened` to
  `client_added` to `visit_recorded`;
- first reminder: the first `app_opened` with `reminder_sent` true. It can be a
  day or more late;
- coming back: retention on `app_opened`;
- the number of sign-ups: the database, because consent is asked only after the
  sign-up.

The user changes the answer with the switch on the Account screen
(`/more/account`), which a build without a PostHog key does not show. Error
reports have no switch.

The user is asked once, on the first-run screen (`/onboarding`, the step before
the client source), while the answer of the signed-in account on this phone is
missing; skipping the first step opens the question too. The step's skip stores
nothing, so the question shows again the next time the screen opens. A build
without a PostHog key does not ask. An account restored on another phone is not
asked by itself, since it has no first run; it is asked if the user opens the
first run from the More tab, and the switch is its other way to agree.

`AnalyticsConsentService` keeps the answer on the phone, in `app_settings`
(`analytics_consent`), together with the account id. Another account's answer
counts as none, and the wipe of the account's data removes it. A withdrawal
stops new events at once; events already queued on the phone still go out.

## Offline-first sync

### Principles

- The phone is authoritative for the technician's own data. The server keeps a
  copy so that reminders can be sent and so a new phone can restore everything.
- UUIDs generated on the phone, so inserts never wait for the server: v4,
  except a trade or service type copied from the default catalogue while
  signed in, which gets UUID v5 of its `template_key` in the user's id, and a
  visit item, which gets UUID v5 of its `equipment_id` in its `visit_id`, so
  two phones that seed one account or tick the same item write the same rows
  (`BACKEND_SCHEMA.md`, "Ids of default-catalogue rows", "visit_items"). While
  signed in, the catalogue is copied only after the first pull has finished:
  before it the phone does not know what the account holds, so a copy could add
  trades the account never picked. The sync does not seed a new
  account: the first-run screen does, by copying the picked trades or, when
  skipped, the whole catalogue (`CatalogService.ensureDefaults`, which does
  nothing once the account has a service type or defaults, deleted ones
  included); before the first pull, "Przywróć domyślne" says the data is still
  downloading, and the client form fills its pickers when the types arrive.
- Every synced table, locally and remotely, has `id`, `user_id`, `created_at`,
  `updated_at` (set by the writer, the LWW clock) and `deleted_at` (soft delete).
- The server adds `server_updated_at`, set by a trigger to `now()` on every
  write. **Pulls use `server_updated_at`, not `updated_at`**, so a phone with a
  wrong clock cannot make rows invisible to a later pull.

### Outbox

Each local write appends `outbox(entity, entity_id, op, payload, created_at)`.
`op` is `upsert` or `delete` (a delete is an upsert with `deleted_at` set; the
distinction is only for logging). The payload is the full row as its DTO, so
pushes are idempotent and order-independent within one entity, and a newer
write to the same row replaces its pending entry instead of queueing a second
one. Neither the push nor the pull has to order rows by dependency: the phone
checks foreign keys at commit, and `sync_push` applies tables parents first,
checking each row's keys as it goes so an orphan is rejected on its own.

### Push

`SyncService` reads the outbox a batch at a time (500 rows, parents first:
profiles, trades, service types, clients, equipment, appointments, visits,
visit items, devices, reminders; then by outbox id), sends each batch to the
`sync_push(changes jsonb)` RPC grouped by table, and pages past the last
entry sent, so rows the server keeps rejecting never hold up the rest. A
returned call acknowledges every row sent: in one transaction the phone
deletes the acknowledged outbox entries by their local `id`, keeps each
`rejected` row with `last_error` (`"<sqlstate>: <message>"`) and in `attempts`
the number of answers in a row that rejected it (zero for 23503: such a row
only waits for its parent),
and stores the `stale` rows. A write during the push replaces the row's
pending entry with a new one (`upsertSynced`); deleting by `(entity,
entity_id)` would drop that newer change unsent. A stale row is the server's
version of a row that lost last-write-wins or that the server refused (a
reminder already sent); the phone stores it as it comes, even when its
`updated_at` is older than the phone's copy, unless the phone wrote the row
again during the push, whose pending entry the next push sends. A failed
call (`SyncFailedException`: offline, unauthorized, server) acknowledges
nothing and writes nothing on the rows, so it neither counts nor clears a
refusal; the pull still runs, so a
batch the server fails as a whole never keeps the phone from receiving. A
row the server has purged comes back under `purged`: the phone deletes its
copy and the outbox entry. The wire contract is in `BACKEND_SCHEMA.md`, "Sync
support in Postgres".

### Pull

`SyncService` then calls `sync_pull(since timestamptz)` with the stored
`sync_state.last_pulled_at`, null on a phone's first pull, and receives every
row of every table with `server_updated_at > since`, including soft-deleted
ones. A row is stored when `incoming.updated_at > local.updated_at`, compared
as instants (the stored text has 3 or 6 fractional digits, so text order is
wrong), through the DTOs and the shared row mappings, and without an outbox
entry. `last_pulled_at` is set to the response's `server_now` in the same
transaction as the rows. That `server_now` is not the server's clock but the start of
the oldest transaction still open, less a margin, so a row that was being
written during the pull still reaches the next one; the overlap is harmless
under LWW. A row the build cannot decode (an unknown enum value
or `template_key`, a missing field), a table it does not know, a row a local
constraint refuses and a row whose parent was skipped (found with `PRAGMA
foreign_key_check` before the commit, then left out) are skipped and
reported: a log line each with table and error type, never the id or the values, and one
`ReportingService.recordError` per batch. The cursor moves past them, so a
later build that knows the value gets such a row only when it changes again
on the server. In the same transaction the phone recomputes the due-date
caches of the equipment the stored rows touch (stored equipment, the
equipment of stored visits and visit items, of stored service types), for
pulled and stale rows alike: a visit recorded on another phone moves the next
due date even when this phone's equipment row won last-write-wins. Only a
changed cache is saved, through the outbox like any other edit, stamped no
earlier than the row it replaces, so another phone's clock running ahead
cannot bounce it back. The equipment of a skipped visit or visit item is
never recomputed by the sync, in that pull or a later one
(`sync_state.incomplete_equipment`): the phone lacks part of its history, and
the cursor has moved past it, so its cache stays as pulled rather than go
back to an older date.

The same response lists under `purged` the ids the server has physically
deleted since `since` (none for a null `since`), from `tombstones`, which hold
the same watermark as `server_updated_at`. The phone deletes those rows with
their local children and drops their outbox entries, in the transaction that
applies the pull.

### Purge

`purge_deleted()` runs nightly at 03:00 UTC from `pg_cron` (job
`purge-deleted`), after the 02:30 waitlist purge. It hard-deletes soft-deleted
rows 30 days after the server received the deletion (`server_updated_at`)
in every synced table but `profiles`,
reminders whose `send_at` is more than 12 months past, and Supabase Auth's
audit entries older than 30 days, and leaves a tombstone for every synced row
it removes, cascaded children included. Account deletion leaves none. Details
in `BACKEND_SCHEMA.md`, "`tombstones`".

On the phone, `SyncService` applies the `purged` of either RPC in the
transaction of that call: for a pull after the changes and before
`last_pulled_at`, for a push after the acknowledgement and the stale rows
(`SyncRepository.applyPurged`). It hard-deletes each listed row it holds,
whatever its `updated_at`, in the server's order; the local foreign keys,
which mirror the server's, take the children and clear the optional links.
The outbox entries of the deleted rows go, and a pending entry whose link was
cleared is written again from the row as it now stands, under a new entry id
so the next run sends it. An id the phone does not hold is skipped. A push
answered with `purged` stops paging and the run goes again from the first
entry, so rows the purge queued go out parents first.

- A purged service type that local equipment, deleted or not, still points at
  is recreated first (`CatalogService.recreateServiceTypes`, decided by the
  owner on 2026-12-03): a live copy under UUID v5(purged id, `recreated`),
  reused when another phone made it already (and made live again if it was
  deleted), with no `template_key` and the
  catalogue's Polish name when the row had none. The equipment moves to it,
  both through the outbox, and then the type goes.
- The equipment of a purged visit or visit item gets its due dates
  recomputed.
- Purged default-catalogue ids are kept in `sync_state.purged_default_ids`: a
  default copied again takes a v4 id, since its v5 id stays tombstoned, and
  it counts as a deleted default: the gate does not send such an account to the
  first-run screen, and `ensureDefaults` copies nothing.
- When this phone's own `devices` row is purged, `DevicesService` mints a new
  `sync_state.device_id` and registers again.

The phone runs no purge of its own (dropped on 2026-12-04, after review): it
deletes a row only when `purged` names it. A purge on its own clock would
remove only what the nightly job removes anyway, at most a day earlier, and
running before the server's it could bring back a row the server had just
purged, or leave a client another phone restored in between without the
children this phone's cascade removed. A build without a backend keeps its
soft-deleted rows.

Not yet: a phone restored with a null `since` learns of a purged default only
when a re-add of it comes back `purged`, so that one re-add disappears once
and the next takes a v4 id.

### Triggers

`SyncService.sync()` is push, then pull, one run at a time; a trigger during
a run asks for one more. Account deletion requests and the wipe that follows
them take turns with the runs. It runs only while `UserSessionObserver` holds a
session, and only for the account whose id the first run stored in
`sync_state.user_id`: the local tables are not keyed by user. When another
account signs in, the run wipes the previous account's local data first
(`SyncRepository.wipe()`: every synced table, the outbox, `sync_state` but
the device id, and the account's progress keys in `app_settings`), in one
transaction with the new `user_id`. It does so at once when the outbox is empty, checked inside
that transaction; with unsent changes the run stops with
`SyncFailure.otherAccount` and no retry until the user agrees on the
restore screen (`SyncService.wipeOtherAccount()`, which wipes through the
next run) or signs out. A phone with no `user_id` (a fresh install) keeps
its rows and pushes them. `SyncService.init()`, awaited before `runApp`,
reads which account's first pull has completed here (`SyncStatus.restoredUserId`,
set again when a pull commits and cleared by a wipe) and whether that account
never had a catalogue (`SyncStatus.needsOnboarding`, from
`CatalogService.isUntouched`, set in the same status change and cleared by
`CatalogService.copyDefaults` and `ensureDefaults`), so the router's
restore gate (`SyncService.isRestored`, `APP_FLOW.md`, "Start-up and gates")
knows without the network; a failed read counts as not restored. A session
change clears `lastError` and the backoff, and a run of the previous session
that fails afterwards shows nothing and arms no retry. A local fault (the database) is
reported, retried like a failed call and shown as `SyncFailure.local`, so the
restore screen says so instead of spinning. The session is checked
again right before each call, so no row goes out under another session. Triggers: a session appearing (app
start, sign-in); the connection returning (`connectivity_plus`, any network
up after none, checked again on every resume because iOS drops the changes
made in the background); a local write (the newest outbox id rising, 2 s after the
last one; the count alone misses a write that replaces a pending entry). A
failed run retries after 5 s, doubling to 5 min; any trigger runs sooner. A
sign-out cancels the timers, and a response that arrives after it is
dropped. `SyncStatusObserver` holds the pending count, whether a run is
going, the connection (`isOnline`, true until the phone reports otherwise and
always true without a backend), the last error, the restored account and
`needsOnboarding`. The
restore gate reads it, and the app-wide `ConnectionCubit` maps it for the
offline banner, the notice of a refused change (`hasRefusedChanges`, read from
the outbox: an entry with `attempts` of 2 or more) and the offline confirmations (`APP_FLOW.md`, "Cross-cutting
behaviour").
Before a deletion of the account is sent (`SyncService.sendDeletion`),
`sync_state.deletion_sent_for` takes its user id, because the answer can be
lost or the app killed. The marker is removed when the account proves to be
there: a push in which the server stored at least one row (not rejected, stale
or purged; a pull proves nothing, a deleted account's is empty), a sign-in to
that account while the app runs (before its first sync; a session already there
at start is not one, nor is one made during a deletion request that then
succeeds), or `forgetDeletion()`. At every end of a session and at a
start without one, `wipeDeletedAccount()` waits for the run in progress and, in
one transaction, wipes the phone when the marker is set, its account is not
signed in and `sync_state.user_id` is not another account's. A failed wipe is
tried three times, a second apart, then reported once without the account id;
the marker stays for the next start. Another account signing in while the
marker is set wipes the old data without asking about unsent changes. A run in
another engine does not see this engine's sign-out, so every transaction that
stores the server's answer first checks that `sync_state.user_id` is still the
run's account, and otherwise stores nothing.
On Android, in a build with a backend, a periodic background run
(`workmanager`) sends what was left unsent when the app is not opened again:
registered while somebody is signed in, every 15 minutes at most, only with a
network, cancelled by a sign-out ("Platform notes", "Background sync").
Nothing is ever dropped from the outbox except an acknowledged entry.

### Why this is enough

One user per account means conflicts only arise between the same person's two
devices or a phone that was offline for a long time. Last write wins on
`updated_at` is what the technician would expect in both cases. Multi-technician
support (later) will need per-field merges or CRDTs for a few tables; the schema
already carries the timestamps that would need.

## SMS on the server

**Schedule.** `pg_cron` runs in GMT and calls `call_reminder_job()`, which queues
a `POST` with `Authorization: Bearer <REMINDER_JOBS_SECRET>` through `pg_net`.
`send-due-reminders` runs at 01:10 and 04:10, after local midnight and before
08:00 in Poland all year;
`send-pending-sms` runs every 5 minutes. The address and the secret are the
Vault entries `reminder_jobs_url` and `reminder_jobs_secret`; with neither the
jobs stay idle (`supabase/README.md`, "Reminder jobs").

**A failed night.** The request is only queued, so those cron runs succeed
whatever the function answers. At 08:30 UTC `check_reminder_jobs()` reads
pg_net's answers and fails, with the reason in `cron.job_run_details`, when
`send-due-reminders` gave no answer in the last 5 hours or an account failed, or
nothing answered for sending in 15 minutes or the run stopped early. It looks at that
moment only. At 08:47 UTC `.github/workflows/check-reminder-night.yml` reads the
stored result of that run on staging and production
(`tool/check_reminder_night.sh`, which calls `reminder_jobs_status()` with the
publishable key). Its run fails when the check failed, did not run or has not
finished, or when the project does not answer, and GitHub mails whoever created
the workflow, or last changed its cron line or switched it on again, if mail for
failed runs is on in their notification settings. A reminder that expires because its account
has no valid period, or has used up its day or its month, leaves the check green on purpose.

1. **Materialise.** `send-due-reminders` may run at any time between local
   midnight and 08:00, because `send_at` holds the hour. For each
   account with reminders on and a business name and phone:
   - Today, 08:00 and midnight are in `Europe/Warsaw` for every account;
     `profiles.timezone` is not read.
   - A service is due when `equipment.next_due_at` minus one of
     `profiles.reminder_offsets_days` (default 30 and 7) is today. A missed day is
     not made up. Equipment without a `next_due_at` gets none; an archived service
     type still counts.
   - One reminder per client, due date and offset: services with the same due
     date share one SMS, and `equipment_id` is set only when there is one piece
     of equipment.
   - None for a soft-deleted client or equipment, a client without a phone or
     with `clients.reminders_enabled` false, or a client with an open booking
     (status `planned`, not deleted, starting at or after local midnight today,
     however far ahead).
   - The row is `kind = 'due'`, `status = 'pending'`, `send_at` 08:00 of that
     local day. A unique index on `(client_id, due_on, offset_days)` makes the job
     idempotent, cancelled and deleted rows included.
   - The text is the account's template with the five placeholders filled as on
     the phone (`{usluga}` through `serviceTypeName` in `_shared/catalog/`, each
     name once), then turned into plain letters (no Polish diacritics, typographic
     dashes or quotes), so it stays in the 160-character alphabet
     (`_shared/reminders/render_due_sms.ts`; the app's preview uses the same table).
     Names go in with at most 200 characters each and the template with 1,000; the
     stored text is cut at 4,000.
   - The server creates a row only on the day of sending, so the app works out
     the later days (the next 30) with the same rule, in
     `packages/rewizyta_models/lib/src/reminder/planned_reminder.dart`: a change
     goes into both. Three differences: the phone uses its own time zone, it
     does not work out today, and it sees only a client's earliest open booking,
     so a client left with two may be listed although the server skips them.

   Accounts are handled one by one: one that fails is logged by its id and
   counted, and the rest go on.
2. **Send.** `send-pending-sms` (`POST` with the same bearer secret) runs
   every 5 minutes. Only `due` reminders are sent for now; manual messages written
   by the app (`kind = 'manual'`) will take the same path, so the phone never
   talks to the gateway.
   - A run first settles the queue (`settle_due_sms()`): a pending reminder that
     no longer applies becomes `cancelled` (client soft-deleted, reminders
     switched off for the account or the client, an open booking from local midnight of the reminder's day, or
     no live equipment of the client due on its `due_on`), and one more than 12
     hours past `send_at` becomes `failed` with `expired`. `send_at` is 08:00
     local, so nothing goes out at night and a retry stays inside the gateway's
     24-hour duplicate check.
   - It then claims and sends one by one (`claim_due_sms(p_billing)`, `for
     update skip locked`, oldest `updated_at` first; what it checks is step 4). The claim marks the row `sent` with
     `sent_at` before the gateway is called, so a run that is cut off never sends
     it again; a `sent` row can no longer be cancelled from the phone. A row that
     cannot be decrypted becomes `failed` with `unreadable`, and the claim goes
     on to the next.
   - The gateway's id is stored as `provider_message_id`; "already sent" leaves
     the row `sent` without one; a refusal of the message makes it `failed` with
     the gateway's text; a retryable error puts it back to `pending` after the
     loop; any other error leaves it `sent` and ends the run with a 500.
   - A run sends up to 200 messages, claims nothing after 100 seconds and stops
     after three retryable errors in a row. A retryable refusal about one number
     only (SMSAPI code 52, too many attempts to it) releases that reminder and
     does not count towards the three.
   - A rendered SMS is at most 1,000 characters (`renderDueSms`).
   - Every status change by the server gives a later `updated_at`, so the phone
     pulls it.
3. **Delivery.** With `smsapi`, every send carries `notify_url`
   (`<functions>/sms-webhook/<SMS_WEBHOOK_SECRET>`), and SMSAPI calls it with
   `GET …?MsgId=…&status=…&idx=…`, up to five reports per call as comma lists in
   the same order. `record_sms_delivery()` finds the reminder by `idx`, its id
   without hyphens, so also when no message id came back; a report without a
   readable `idx` is skipped.

   | SMSAPI status | Reminder |
   |---|---|
   | 404 | `delivered`, from any other status |
   | 402 | `failed`, `smsapi: 402 EXPIRED`, from `sent` or `pending` |
   | 405 | `failed`, `smsapi: 405 UNDELIVERED`, the same |
   | 406 | `failed`, `smsapi: 406 FAILED`, the same |
   | 407 | `failed`, `smsapi: 407 REJECTED`, the same |
   | any other (408: the network gave no report) | unchanged, so it stays `sent` |

   SMSAPI repeats a report until it reads `OK`, and may stop calling after too
   many errors, so only our own fault asks for a repeat. The answer is `OK` as
   text (also for an unknown id), 405 for anything but `GET`, 401 for a wrong
   secret, and 500 when the database failed for a report, after the others are
   stored. The app pulls the rows like any other and shows the status in the
   client's history.
4. **Entitlement.** The claim checks it, with `p_billing` taken from
   `BILLING_ENABLED`. A reminder is taken only when `profiles.paid_until` is not
   before the reminder's day (`due_on - offset_days`; the last day counts, no
   date means no sending) and the account has fewer than 300 messages this
   calendar month in `Europe/Warsaw`: reminders of every kind with a `sent_at`,
   so a message the gateway refused does not count and an undelivered one does.
   A message counts once whatever its length. The same count may not pass 50 in
   one day in `Europe/Warsaw`.
   A reminder that may not go out stays `pending`, holds up no other account,
   goes out the same day if a new date arrives in time and otherwise expires as
   in step 2. Two reminders fail instead: `unsupported_number` (not `+48` and
   nine digits) and `too_long` (more than three SMS: over 459 characters, where
   `^ { } [ ] \ ~ |` count twice, or over 201 characters with any character
   outside plain ASCII; `SmsLength` in the app counts the same way). Two overlapping runs may
   each take the last free message. A new account is paid for 30 days
   (`handle_new_user()`). With `p_billing` false none of this applies. Top-ups
   past the pool (`profiles.sms_balance`) are planned and not checked yet. See
   "Billing".

The gateway adapter is a TypeScript interface (`send({to, body, from?,
reference?}) → providerMessageId`, `functions/_shared/sms/`) with an SMSAPI
implementation and a `console` stub used locally and in tests (it does not start
on a hosted project, and neither does the mail one). `reference` is the
reminder's id: the vendor refuses a second message with it (`alreadySent`; SMSAPI
`idx` + `check_idx`, for 24 hours) and returns it in its delivery report. A failure
says whether a retry may
succeed (network, rate limit, the vendor's own fault, or our account at the
vendor: token, credit), so an empty balance leaves reminders pending rather than
failed. A timeout or an accepted reply without a readable id is final, because
the message may have gone out and a retry would send it twice. Sender name registration (e.g. `KOMINIARZ`) is a manual, per-gateway
step documented in `supabase/README.md` once done.

## Billing

Passes and top-ups are Google Play one-time products (`pass_12m`, `pass_1m`,
`sms_200`), bought in-app with `in_app_purchase` and granted only by the server.
See `docs/PRD.md`, "Pricing", for why this and not a web checkout.

1. The app completes the Play purchase flow and posts the purchase token and
   product id to `verify-purchase` (authenticated as the user).
2. The function verifies the token with the Play Developer API
   (`purchases.products.get`, a Google Cloud service account whose JSON key is
   a function secret), inserts a `purchases` row (the unique `purchase_token`
   makes the call idempotent), extends `profiles.paid_until` or adds to
   `profiles.sms_balance`, and acknowledges and consumes the product so it can
   be bought again.
3. The app pulls `profiles` like any other table; the purchase is "pending"
   in the UI until the pull shows the new date. If the phone was offline when
   the store completed the purchase, `in_app_purchase` redelivers it on the
   next start and the app retries the call.
4. `BILLING_ENABLED` (function secret, `true` or `false`; `send-pending-sms`
   does not start without it) gates all of this. With `false`,
   `send-pending-sms` ignores `paid_until` and the monthly pool (and, once
   built, `sms_balance`), so a self-hoster with their own gateway account has no
   billing at all and configures no Play products.

Renewal: a push and an e-mail seven days before `paid_until`, and the app shows
the date on the settings page. Google is the merchant of record; we invoice
Google monthly with reverse charge and issue no customer invoices.

## E-mail: auth, waitlist and unsubscribe

One transactional e-mail provider, EU-hosted, used for two things:

- **Supabase Auth mail** (the sign-up confirmation and the password reset;
  after MVP also the client portal's sign-in codes) through the project's
  custom SMTP settings. Supabase's built-in sender is rate-limited
  and not for production.
- **Waitlist mail**, sent by edge functions through an `EmailGateway` adapter
  (`functions/_shared/email/`) with a `console` stub for local development.

Provider: **Brevo** (Paris; free plan of 300 mails a day, SMTP + API) to start,
**Scaleway Transactional Email** (Paris; pay per 1,000) when volume outgrows
it. Both are EU companies with EU data centres; the swap is one adapter class
and an env var. No US providers (Resend, Postmark, SendGrid, Mailgun US) for
user data. Brevo's own contact lists are not used: the list is ours.

Brevo, as set up for the waitlist: the sending domain is `rewizyta.rsapps.org`
(Brevo code, DKIM and DMARC records at Cloudflare, all DNS-only; tracked
links go through the branded subdomain `em.rewizyta.rsapps.org`), the sender
`lista@rewizyta.rsapps.org` has no mailbox, and `WAITLIST_REPLY_TO` sends
replies to a real one. Two Brevo behaviours to know: API keys block unknown IPs
30 days after first use unless IP blocking is switched off, and edge functions
have no fixed IPs, so it is off; and transactional mail always carries an open
pixel and rewritten (redirected) links, which only Brevo support can switch
off. The privacy notice says so, and the confirm and unsubscribe links must be
checked to arrive with their `#t=` fragment after the redirect.

**Auth mail carries a code, not a link.** The confirmation and recovery
templates (`supabase/templates/confirmation.html`, `recovery.html`, Polish)
show the 6-digit `{{ .Token }}` and no `{{ .ConfirmationURL }}`: the user types
the code on Logowanie and the app calls `verifyOTP` (type `email` for the
sign-up, `recovery` for the reset, then `updateUser` with the new password).
No deep links, so no app links to verify and nothing for a mail client to
pre-fetch. A third template, `password_changed_notification.html`, tells the
owner the password changed; it carries neither a code nor a link. Locally
`config.toml` wires the templates, turns confirmations on, sets the minimum
password length to 8 (`minPasswordLength` in `rewizyta_models`), turns secure
password change on (see "Account export and deletion", re-authentication) and
the password-changed notification; the mails land in the mail catcher on port
54324. The hosted projects take the same settings by hand in the dashboard
(Auth → SMTP: Brevo's SMTP host, port and SMTP key, a sender on the
authenticated domain `rewizyta.rsapps.org`; Auth → Email templates: the two
subjects and bodies, and the "password changed" notification on, with its
subject and body; Auth → Providers → Email: confirm e-mail on, secure password
change on, OTP length 6, OTP expiry 3600 s; Auth → Policies: minimum password
length 8, no extra character rules; Auth → Sign In / Providers: anonymous
sign-ins off; Auth → Providers → Email: an address change confirmed on both
addresses; Auth → Rate Limits: the limits on sign-ups and on mails sent;
Data API: exposed schemas `public` and `graphql_public` only, at most 1,000 rows
an answer), because `config.toml` is not pushed to hosted projects.

**Changing the password in the app.** `AuthService.changePassword` checks the
length of the new password, signs in with the current one (a wrong one is
refused and the session stays), checks that the session is still the same
user's, then calls `updateUser`. After a sign-out while that sign-in waits (up
to its 20 s timeout), the session it saved is ended and nothing is changed; a
new sign-in waits for it first. The sign-in also gives the session from the
last 24 hours that secure password change asks for. For the rest of the app
the session does not change. A new password equal to the current one counts as
saved. A timeout, no response, a 5xx or an answer without a user on
`updateUser` is `passwordUnconfirmed`: the password may or may not be saved,
and the user is told to try again. The server ends the account's other
sessions (seen on the local stack, S312): a phone signed in before the change
has its next refresh refused (`refresh_token_not_found`) and returns to the
sign-in screen. That refresh comes up to an hour later (`jwt_expiry` = 3600 in
`supabase/config.toml`), so a sign-out from the server does not take effect at
once; the phone then deletes its exported files, as at a sign-out by the user,
and keeps its unsent changes. The phone that changed the password keeps its
session.

We keep the mailing list ourselves so no vendor owns it:

1. **Sign-up.** The waitlist form posts `{email, answers, phone, consent,
   source}` plus a decoy anti-spam field to `waitlist-signup` (`answers` are
   the seven survey questions as option keys, checked against
   `_shared/waitlist/survey.ts`; the phone number is optional, normalised to
   E.164 and taken only with the consent tick; the older `{email, trade,
   source}` shape still works). The function checks the origin, the
   input and three rate limits, then calls `waitlist_signup()` in SQL, which
   inserts the row with a `confirm_token`, an `unsubscribe_token` and a
   `promo_code`, and sends the double-opt-in mail. The page shows the promo
   code right away so the visitor has a reason to keep it. An address that is
   already on the list never gets its code in the response, only by mail, so
   typing someone else's address reveals nothing but the fact that it is
   known. From the launch day on (the date in `waitlist_launch`, in
   Europe/Warsaw) `waitlist_signup()` returns `closed` for every address and
   writes nothing, and the function answers 410 `{"error": "signup_closed"}`
   with no mail; the decoy field, the input checks and the rate limits still
   answer as before. Links already sent keep working.
2. **Confirm.** The mail links to the site's `/potwierdz/#t=…` page, which has
   a "confirm" button that posts the token to `waitlist-confirm`; that sets
   `confirmed_at`. Only confirmed rows ever receive a second mail (GDPR
   consent is the confirmation). The link opens a page instead of acting on
   GET because corporate link scanners open every URL in a message and would
   confirm on the reader's behalf; hosted functions also rewrite `text/html`
   on GET to plain text, so the page has to live on the site anyway. The token
   rides in the fragment, which never reaches a server log.
3. **Unsubscribe.** Every mail carries the site's `/wypisz/#t=…` page in the
   body (a button again) and `waitlist-unsubscribe?token=…` as `List-Unsubscribe`
   / `List-Unsubscribe-Post` headers (RFC 8058 one-click, required by
   Gmail/Yahoo since 2024; mail providers POST to it). A GET on that URL is
   redirected to the page. The function sets `unsubscribed_at` and drops the
   phone number; the row stays so we never mail that address again and can
   prove the opt-out. Typing the address into the form again only mails a new
   confirmation link; the opt-out holds until that link is used, so nobody can
   lift someone else's. Brevo adds
   its own `List-Unsubscribe` to transactional mail as well, and a click on it
   blocks the address at Brevo without telling us. Before launch, check with a
   real send which header wins; if Brevo's does, add a webhook that mirrors
   Brevo unsubscribes into `unsubscribed_at`.
4. **Launch mail** is the edge function `waitlist-launch-mail`. There is no
   schedule: the owner starts every batch with `POST` and
   `Authorization: Bearer <WAITLIST_LAUNCH_SECRET>` (`verify_jwt` is off; the
   function compares the secret in constant time before it reads the body, and
   sends no CORS headers). The optional body `{"limit": n}` takes 1 to 100,
   default 50. Up to `limit` times, the run takes one address from
   `waitlist_claim_launch_mail()`, which stamps `last_mailed_at`, and sends it
   one mail through the same adapter, after logging the row id. A run that is cut
   off leaves marked the address in flight and up to two refused ones it had not
   released yet. No address is claimed once the run has taken 100 seconds
   (`stopped`). One provider call is given up after 10 seconds. It answers
   `{sent, failed, stopped, done}`. A retryable provider error (network, 429,
   5xx) releases the address and stops the run (`stopped`). Any other provider
   error counts in `failed`: the address stays marked if a later mail in the run
   is sent and is released if none is, and three in a row stop the run and
   release all three. A mail the provider accepted without a message id, or did not
   answer about in time, may have gone out: it counts in `failed`, stays marked and stops the run. A dropped
   connection or a 5xx after the provider accepted a mail cannot be told apart
   from one before, so that address can get the mail twice. Releases happen after the last claim, or a released
   address would be claimed again at once. A database error answers 500, and so
   does an error that is not the provider's; that address stays marked, since
   its mail may have gone out. `done` means no address was left and none was
   released. Logs hold row ids, counts, database errors and the provider's HTTP
   status or error code. Later sends need their own mark.
5. **Promo code.** After launch the technician enters the code in the app's
   onboarding (the step after the trades, shown only with a profile on the phone).
   The app calls it through
   `AccountService.redeemPromo`, with a sync before (a waiting profile edit
   would make the pull skip the new date) and after. The first sync gets 15
   seconds: when it runs out, or it ended without a connection, the code is not
   sent and the app reports that it is offline. It sends `POST {"code": "<as
   typed>"}` to `redeem-promo` with the user's session (`verify_jwt = true`; the
   function checks the caller itself and takes the user id from the token).
   Case, spaces and dashes do not matter, `REWI` may be left out, and `O`, `I`
   and `L` read as `0` and `1`. `redeem_promo()` (service role,
   `BACKEND_SCHEMA.md`) sets `redeemed_at` / `redeemed_by` and moves
   `profiles.paid_until` to the later of its value and today + 90 days, today
   being the date in `Europe/Warsaw`. A code pays out once its address is
   confirmed (`confirmed_at`, step 2): before that the answer is `unconfirmed`,
   nothing is written, the try counts in the hourly limit, and the same code
   works after the confirmation. One code, one account; one account, one
   code (`promo_redemptions`). A repeat by the same account
   succeeds while the code's row exists, so a lost answer is retried.

   | Case | Status | Body |
   |---|---|---|
   | redeemed, or repeated by the same account | 200 | `{"status": "redeemed", "paid_until": "YYYY-MM-DD"}` |
   | no such code, or not the shape of a code | 404 | `{"error": "unknown_code"}` |
   | used by someone else | 409 | `{"error": "code_used"}` |
   | the code's address is not confirmed | 409 | `{"error": "unconfirmed"}` |
   | the account has used another code | 409 | `{"error": "account_redeemed"}` |
   | more than 10 tries in an hour | 429 | `{"error": "rate_limited"}` |
   | not JSON, or `code` is not a string | 400 | `{"error": "invalid_request"}` |
   | no signed-in user | 401 | `{"error": "unauthorized"}` |
   | not `POST` | 405 | `{"error": "method_not_allowed"}` |
   | anything else | 500 | `{"error": "server_error"}` |

   The code reaches no log.

Abuse controls on the public functions, all without a CAPTCHA or a third-party
script: the decoy field (a filled one gets a fake success and nothing is
stored), an origin check, 5 sign-ups per caller per 10 minutes, 120 for
everyone per hour and 200 for everyone per 24 hours (`rate_limits`; the
per-caller key is an HMAC of the IP), and at most one mail per address per 15
minutes. The windows are fixed, so the daily one is the UTC day. The overall
caps keep the sign-up mails within the mail provider's daily quota.

A signed-in account stores a limited number of rows per table
(`BACKEND_SCHEMA.md`, "row_counts").

The website and the waitlist page still ship no scripts other than the form,
and set no cookies.

## Account export and deletion

GDPR asks for both without undue delay; a self-hoster should not have to
write them, so they are server functions. The export is called from the Account
screen (`/more/account`), where the deletion starts too, and for one client
from the client card (`/clients/:id`).

Both functions are built (M5, 2026-12-03) in `supabase/functions/`. The app
calls them with the user's session. `verify_jwt` is on for both, but the
gateway also passes the legacy anon and service-role JWTs and a bare `apikey`,
so each function verifies the caller itself (`_shared/auth.ts`):

- `auth.getClaims` checks the signature (ES256, against the JWKS) and the
  expiry.
- The caller must have `role = authenticated`, a UUID `sub`, and must not be
  anonymous.
- The user id comes only from the verified token.

Both functions answer only `POST`; any other method gets 405. Errors are JSON
`{"error": "<code>"}`.

**Export** (`export-account`): returns a ZIP of the caller's data.

| Request | Answer |
|---|---|
| No body, or `{}` | The whole account: `<table>.json` and `<table>.csv` for each of the ten synced tables, `profiles` included |
| `{"client_id": "<uuid>"}` | One client, to answer that client's access request: `clients` (that row), plus the `equipment`, `appointments`, `visits` and `reminders` naming it, plus the `visit_items` of those visits |

- The success answer is `200`, a ZIP sent as `application/octet-stream`, with
  `content-disposition: attachment; filename="rewizyta-YYYY-MM-DD.zip"`. Not
  `application/zip`: Supabase's Dart and JS function clients return bytes only
  for `octet-stream`, and decode anything else as text. The Dart client sends
  no body when it is given none, and that counts as the whole account.
- Error answers:
  - `401 unauthorized`;
  - `400 invalid_request` (a body that is not a JSON object, or a malformed
    id);
  - `404 not_found` (a client the caller does not have);
  - `500 server_error`.
- The data is `sync_pull(null)` run as the caller, so RLS and the sync's own
  decryption apply; there is no second decrypt path. Soft-deleted rows are in
  it, because they are data we still hold.
- The JSON files are the rows exactly as pulled. The CSV is RFC 4180 with
  CRLF line ends and a byte-order mark, so a spreadsheet reads the Polish
  letters. Its columns are the first row's keys; an empty table gives an empty
  file. Lists are written as JSON.
- Cells get no formula escaping. No third party writes data yet, and a `'`
  before `+48…` would rewrite every phone number. Revisit this when the client
  portal lets a client write.
- Measured locally, 13,500 rows (2.9 MB) zip in about 110 to 160 ms. The ZIP
  is fflate's, pinned in `supabase/deno.lock`.
- The app saves the ZIP through the system share sheet. It writes it to
  `<temporary directory>/export/rewizyta-YYYY-MM-DD.zip` for the whole account
  and `rewizyta-klient-YYYY-MM-DD.zip` for one client (the phone's date; no
  client's name);
  on Android `share_plus` copies it to `<temporary directory>/share_plus`. Both
  stay until the next export, app start, sign-out or account deletion,
  whichever comes first, because the receiving app may still be reading; then
  `clearExports` deletes them. A failed clean-up stops none of those.
  A sign-out from the server counts too: it takes effect at the next token
  refresh, up to an hour later (`jwt_expiry`), not at once, and `AuthService`
  deletes the files at that moment. A clean-up that fails there goes to
  `ReportingService` and changes nothing else.
  An export that ends while the app is not resumed keeps the ZIP in memory and
  opens the sheet after the return (Android may block a sheet opened from the
  background); a screen left by then drops it.
- On the phone, `AccountApi` (`SupabaseAccountApi` in
  `apps/mobile/lib/app/integrations/`, `NoopAccountApi` without a backend)
  calls both functions, each with a 60-second limit. A failure is an
  `AccountFailedException` that carries only its reason, never the answer.
- The ZIP is the server's copy, so `AccountService.fetchExport` sends the
  unsent changes first. When some stay unsent it throws
  `UnsentChangesException` with their count and fetches nothing, unless the
  caller asks to export without them.

**Deletion** (`delete-account`):

1. The deletion starts on the Account screen (`/more/account`). Its sheet asks
   the technician to export first, then to re-enter the password and type the
   confirmation word. The app signs in again with that password
   (`signInWithPassword`) and calls the function with the new session's token.
   It sends no reason. The function accepts an optional
   `{"reason": "<code>"}`, one of `no_longer_needed`,
   `missing_feature`, `too_expensive`, `switched_app` and `other`
   (`deletionReasons` in the handler). Any other reason is `400
   invalid_request`: free text could carry personal data into
   `account_deletions`, which is kept for good, and a check constraint there
   holds the same list.
2. **Re-authentication.** The token's `amr` must hold a `password` entry from
   the last 5 minutes; otherwise the answer is `403 reauthentication_required`.
   - It is `amr` and not `iat` because a refresh issues a new `iat` but keeps
     each method's original timestamp. Checked locally: only `amr` tells a
     password typed just now from a session kept alive for weeks.
   - A missing or malformed `amr` fails.
   - A stolen access token could otherwise get past this check by setting a
     new password (`PUT /auth/v1/user`) and signing in with it. Secure
     password change (`secure_password_change` in `config.toml`; the hosted
     projects need it set by hand, an open item in `IMPLEMENTATION_PLAN.md`,
     M5) makes that change ask for a reauthentication code
     sent to the account's address, but only when the session is more than
     24 hours old: GoTrue's "or have logged in recently" is a session created
     in the last 24 hours. A token from a younger session still changes the
     password without one; the "password changed" mail to the owner is then
     the only signal. The reset by code is unaffected, because `verifyOTP`
     (type `recovery`) starts a new session and `updateUser` follows at once
     (checked against the local GoTrue on 2026-12-04, with a session aged to
     two days refused).
3. The function then runs `delete_account` with the service role, in one
   transaction (`BACKEND_SCHEMA.md`, "`account_deletions`"). It:
   - cancels every `pending` reminder, so nothing goes out after the account
     is gone;
   - drops the per-user data key from Vault, so no ciphertext of the user's
     left in the live database can be decrypted (backups: step 9);
   - deletes the `auth.users` row. That ends every session, and the
     `on delete cascade` on every `user_id` hard-deletes the user's rows in
     every synced table (the second exception to "nothing is physically
     deleted");
   - deletes the user's entries in Supabase Auth's audit log,
     `auth.audit_log_entries` (see step 7);
   - writes `account_deletions(user_id_hash, requested_at, completed_at, reason)`.

   No storage bucket exists yet, so there are no storage objects to delete.
   The first feature that stores files adds its own delete here.

   The auth user goes with a SQL delete inside the transaction rather than
   through `auth.admin.deleteUser`. That keeps the deletion atomic, the same as
   the e-mail path, and avoids the `user_deleted` audit entry that the admin
   API writes with the address in it. Supabase's docs allow deleting from
   `auth.users` directly.
4. It answers `200 {"status":"deleted"}` only after the transaction commits.
   A failure is `500 server_error`, and nothing has changed.
   - The deletion is safe to repeat, so the app calls again after a 500 or a
     lost answer.
   - A retry of a delete that did commit answers 200 when the token is checked
     locally, which is what an asymmetric signing key (ES256, the local
     stack's) gives. A project still on a symmetric (HS256) key checks with the
     auth server instead, and the retry gets 401, because the user is gone. So
     a 401 after a sent delete also means "deleted".
   - A deletion asked for while one runs (the sheet was swiped away and
     opened again) waits for it. After a success it ends as deleted and sends
     nothing.
   - A retry after the 5-minute window fails at the sign-in instead, because
     the password no longer works. The app reads that refusal as "deleted" only
     for the password of the unconfirmed attempt, before a restart (table
     below).
   - What the app (`AccountService.deleteAccount`) makes of each answer. A
     marker in `sync_state` says that a deletion was sent.

     | Answer | First attempt | A deletion was already sent |
     |---|---|---|
     | Sign-in: `invalidCredentials` | wrong password | deleted, if it is the password of the unconfirmed attempt and no sync has shown the account since |
     | Sign-in: any other failure | shown | shown |
     | Delete: success | deleted | deleted |
     | Delete: `unauthorized` | refused | deleted |
     | Delete: `reauthenticationRequired`, `notFound` | refused | refused |
     | Delete: `offline`, `server` | unconfirmed | unconfirmed |

     `server` is unconfirmed because a gateway error after the commit and an
     unreadable success look the same. Refused removes the marker and switches
     analytics back on if this attempt switched it off. Unconfirmed keeps the
     marker, the session and the data, leaves analytics off, and keeps the
     password in memory only; after a restart a refused password is a wrong
     password, and the phone is wiped when the server ends the session.
   - Deletions and password changes of `AccountService` run one at a time.
   - While the request is out, no sign-in and no sign-out runs
     (`AuthService.holdSession`), so it stays with the account it started for.
5. A concurrent push from another phone cannot leave a row behind. Its foreign
   key to `auth.users` waits for the deletion's row lock and then fails. A row
   that committed first is removed by the cascade from `auth.users`.
6. Outside the database:
   - The PostHog person is deleted through the EU API
     (`delete-account/posthog.ts`, below). Its `distinctId` is the account id,
     which analytics events carry.
     Error reports carry no user id, only a random installation id.
   - The SMS gateway keeps its own delivery logs under its DPA, as stated in
     the privacy policy.
   - A confirmation e-mail goes to the address that was on the account.

   The PostHog delete (`delete-account/posthog.ts`):
   - It sends `POST
     https://eu.posthog.com/api/projects/<POSTHOG_PROJECT_ID>/persons/bulk_delete/`
     with `{"distinct_ids": ["<account id>"], "delete_events": true}` and
     nothing else about the account. PostHog removes the person, and the events
     later in a batch, not at once. It deletes only events captured before the
     request.
   - Switching analytics off on the phone flushes the SDK's queue, so that
     waiting events arrive before that request. This is no guarantee: the flush
     does not wait for delivery and sends nothing offline.
   - The key is `POSTHOG_PERSONAL_API_KEY`, a personal API key with the scope
     `person:write` only, not the project key that ships in the app. Without it
     and the project id nothing is sent; with one of the two, one log line names
     the missing one.
   - It runs after the commit, in the background, independently of the e-mail,
     after every successful call, so a repeated call tries again. An account
     that never agreed to analytics has no person, which counts as success.
   - One try of at most 10 seconds, no queue. A failure logs `delete-account:
     PostHog did not delete <account id>`, and the operator repeats it by hand
     (`supabase/README.md`, "Deleting an account on request").

   The e-mail (`delete-account/mail.ts`):
   - `delete_account` returns the address only to the call that deleted the
     account, so a repeated call mails nothing.
   - The function sends it through the e-mail adapter after the commit, in the
     background (`EdgeRuntime.waitUntil`), so the answer does not wait.
   - The sender is `ACCOUNT_FROM_EMAIL` with the name `Rewizyta`; replies go to
     `ACCOUNT_REPLY_TO` when set. Without a sender or a working
     `EMAIL_PROVIDER` no mail goes out, one log line says which setting, and
     the deletion works as before.
   - One try, no queue. A failure is logged with the provider's status when
     there is one, without the address or the provider's text.
   - A deletion the operator runs by hand sends none; the runbook ends with a
     written reply.
7. **The auth audit log** (`auth.audit_log_entries`, GoTrue's table) names a
   user by id and by address. The owner decided on 2026-12-03 to purge it.
   - The user's own events (sign-up, login, token refresh and revoke, password
     change, recovery request, logout) carry `actor_id` and `actor_username`.
     The admin API's events carry `traits.user_id` and `traits.user_email`.
     These shapes were checked locally on 2026-12-03; a failed login writes no
     entry.
   - `delete_account` deletes every entry in which any string in the payload,
     at any depth, equals the user's id or address, ignoring case. A key that
     GoTrue adds later is caught too. An empty address matches nothing, so an
     account without one cannot take every `"user_phone": ""` with it.
   - The deleted entries take their `ip_address` with them.
   - The user's rows in `auth.flow_state`, GoTrue's sign-in records, go at the
     same point. They hold the user's id without a foreign key.
   - The purge runs after the `auth.users` delete. A login or refresh writes
     its entry in a transaction that touches the user's session rows. One
     that was already running therefore makes the delete wait, and has
     committed by the time the purge reads. One that starts later fails on the
     deleted rows. An entry GoTrue writes without touching those rows could
     still slip in during the scan. The backstop is the nightly
     `purge_deleted()`, which deletes every entry older than 30 days.
   - The scan reads the whole table, which has no index on the payload.
   - **Time.** The RPC runs under the 8 s `statement_timeout` that
     `service_role` inherits from the `authenticator` session.
     - Measured locally on 2026-12-03, one account of 15,000 rows (1,500
       clients) with 300,000 other audit entries took 3.8 s through
       `.rpc('delete_account')`. Of that, 1.45 s is the audit scan and about
       2.9 s the cascade.
     - Explicit children-first deletes are no faster.
     - Indexes on the foreign-key columns that have none of their own cut the
       cascade to 1.6 s. Those columns are `appointments.client_id`,
       `reminders.client_id`, `reminders.equipment_id`,
       `reminders.appointment_id`, `visits.appointment_id` and
       `visit_items.equipment_id`.
     - A much larger account, or a much longer audit table on a slower hosted
       CPU, would reach the limit. Those indexes and the nightly 30-day audit
       purge came with `purge_deleted()` (2026-12-03).
8. The phone signs out, wipes the account's data and returns to the sign-in
   screen.
   - The rows of the database go; the encrypted file and its key stay and are
     used again.
   - The session leaves the keystore with the sign-out.
   - There is no push token to delete until a push vendor exists.
   - Other phones are signed out by the auth deletion but keep their data
     behind the sign-in screen until another account signs in. They do not wipe
     on their next start.
   - Their access tokens stay valid until they expire (1 hour), but nothing is
     left to reach: `sync_push` fails per row, and `sync_pull` and the export
     return empty tables.
9. Backups: dropping the key does not reach them. Vault keeps the per-user
   key in the same database, so a backup or dump taken before the deletion
   holds both the key and the ciphertext, and restoring it (with the Vault
   root key) brings the account's data back. Deleted data is gone from
   backups only when those roll off: 7 days on Pro, the self-hoster's own dump
   retention when self-hosted; the free tier keeps no backups. The privacy
   policy states "deleted immediately, gone from backups within 30 days".

There is no grace period: the export step is the safety net, and a paused
account would still be holding third-party personal data.

**By e-mail** (Play asks for a route that works without reinstalling the app,
described on `/usun-konto/`). The request names the account's e-mail address.
We always send a confirmation request to that address and delete only after the
reply from it; we never ask for the password or ID documents. We run the same
deletion as the app, with the service role instead of the user's session,
within a month of the request; the data is gone from backups within 30 days.
The operator runs one command, `delete_account_by_email` (runbook in
`supabase/README.md`, "Deleting an account on request"). It looks the account
up by address and runs `delete_account`, the same transaction as the app's.

## Messaging: start free, swap by config

E-mail, SMS and push each sit behind one adapter with one environment
variable selecting the vendor, so the starting choice is the cheapest one that
is EU-hosted and the move to a cheaper high-volume vendor is a new adapter
class plus a config change, never a schema or app change. The interfaces cover
only what every vendor offers (send, delivery report); vendor-specific extras
(contact lists, templates, campaigns) are deliberately unused, which is also
why the mailing list lives in our own table.

| Channel | Adapter and switch | Start (free or near-free) | At volume | Migration cost |
|---|---|---|---|---|
| E-mail (auth mail, waitlist, deletion confirmation) | `functions/_shared/email/EmailGateway`, `EMAIL_PROVIDER=brevo\|scaleway\|console`; Supabase Auth custom SMTP settings | **Brevo** free plan, 300 mails/day, EU (Paris), SMTP + API, covers auth mail and the waitlist for the first thousands of sign-ups | **Scaleway Transactional Email** (Paris): 300/month included, then about €0.25 per 1,000; or Brevo paid | one class (~60 lines) + two env vars; auth SMTP host/user/password in the Supabase dashboard |
| SMS (reminders) | `functions/_shared/sms/SmsGateway`, `SMS_PROVIDER=smsapi\|serwersms\|console` | **SMSAPI** (Poland) pay-as-you-go, no subscription; "Eco" messages without a sender name for testing, "Pro" with the registered `KOMINIARZ` sender. New accounts get a few test messages free; there is no real free tier for SMS anywhere (rates in `docs/private/BUSINESS.md`) | **SerwerSMS** or **SMSPLANET** volume tiers – prices are close, so the deciding factor is the sender-name paperwork already done; migrate only if the difference pays for re-registering the sender | one class + `SMS_PROVIDER`; the delivery webhook is per vendor, so a second `sms-webhook-<vendor>` route |
| Push | app: `PushNotificationsService`; server: `functions/_shared/push/PushSender`, `PUSH_PROVIDER=fcm\|ntfy\|console` | **FCM**: free, unlimited, the only reliable path on stock Android | stays free; self-hosters can run **ntfy** (free, EU-hostable) via UnifiedPush | one class each side |
| Backend | – | Supabase free (EU) for staging and, until there are paying users, production; kept awake by the keepalive job | Pro $25/month, or self-hosted on a Hetzner VPS (~€5/month) | none: same migrations and functions |
| Error reports | `ReportingService` | PostHog EU free tier, or PostHog self-hosted | PostHog usage-based | key and host only |
| Analytics | `AnalyticsService` | PostHog EU free tier (1M events/month) | PostHog usage-based | key only |

Costs that actually scale with users are SMS and Supabase. SMS is passed
through to the technician as the "Przypomnienia" passes and top-ups
(`profiles.paid_until`, `profiles.sms_balance`), so it is never our fixed cost; everything else stays inside free tiers until a few
thousand accounts. Prices above are 2026 list prices to be re-checked before
each vendor decision.

Rules that keep the swap cheap:

- The adapter interface is the union of nothing: only methods every candidate
  vendor implements. Sender name, `List-Unsubscribe` headers and delivery
  status are inputs/outputs of `send()`, not vendor features.
- Secrets and the provider name are Supabase function secrets (`supabase
  secrets set EMAIL_PROVIDER=brevo BREVO_API_KEY=…`); the code never checks
  which vendor is active outside the adapter factory.
- Every adapter has the same contract test (send a message, parse the
  delivery webhook) run against the `console` stub in CI and against the real
  vendor in a manual smoke test before switching.
- Message history (`reminders`, `waitlist_signups.last_mailed_at`) is ours,
  so switching vendors loses no data.

## Hosting and the free-tier pause

Supabase free projects are **paused after 7 days without API activity** and
resume with a manual click (data kept for up to a year); Pro projects
(from $25/month) never pause. Activity means traffic through the API gateway
(REST/RPC, Auth, Storage, Functions), not internal `pg_cron` runs, so a
project whose only traffic is the cron job can still be paused.

Three tiers, three answers:

| Environment | Plan | Pause handling |
|---|---|---|
| local | `supabase start` | n/a |
| dev / staging | free, EU region | `.github/workflows/supabase-keepalive.yml` calls the `keepalive()` RPC every second day; it updates the one row in `public.keepalive`. A no-op RPC twice a week did not stop staging from being paused in October 2026, so the ping now writes a real table and runs more often; staging has stayed up on it since. |
| production | free, EU region, while there are few users (2026-10-19); Pro or self-hosted Supabase on Hetzner (DE/FI) before reminders go live | the same keepalive job, from the unprotected `production-keepalive` environment. The ping cannot revive a project that is already down: production was unreachable from about 2026-10-26 until it was restored on 2026-11-12 (the dashboard showed "coming up"; cause unknown, staging on the same ping stayed up), the keepalive runs were red the whole time and nobody noticed, and Supabase then warned of inactivity. A red run that says "Could not resolve host" needs a look at the dashboard that day. Free has no backups, so dump the waitlist yourself. A paused production project would silently stop every reminder, so move to Pro before reminders ship. |

Self-hosting is the fully-EU route: the Supabase Docker stack on a Hetzner
VPS (Falkenstein or Helsinki) with the same migrations and functions; the
`keepalive()` function is harmless there. `supabase/README.md`, "Self-hosting",
has the compose notes: the stack, the settings that match `config.toml`, the
extensions and grants the migrations need, the functions and their secrets,
backups and updates.

## Environments and deployment

Three targets share one `supabase/` folder. Nothing is ever applied by hand to a
hosted database.

| Target | What | Backend deployed by | App build |
|---|---|---|---|
| local | `supabase start` on the developer's machine | `supabase db reset` | `--dart-define-from-file=.env` |
| staging | hosted, free tier, EU region (kept awake by the keepalive job) | `deploy-supabase.yml` on every merge to `main` that touches `supabase/` | `.env.staging` |
| production | hosted, EU region; free tier for now (kept awake by the keepalive job), Pro or self-hosted on Hetzner before reminders ship | `deploy-supabase.yml`, started by hand from `main`, after approval on the `production` GitHub environment | `.env.production`; a release reads Infisical |

**Trunk-based.** `main` is the only long-lived branch and is protected by a
ruleset: pull request required, the CI checks required, squash-only merges,
linear history, no force-push. Every merge is deployable and lands on staging by
itself. A release starts by hand from `main`: backend, website, app. The app is released
through Codemagic and fastlane (Android first, see "Releasing the app");
`check-android-release.yml` only builds the release bundle on pull requests, with
a throwaway key and no secrets, and checks that the licence list of the native
Android libraries, `apps/mobile/licenses/android.txt`, is current, and that the
permissions and exported components are the listed ones (see "Platform notes"). There is no `develop` branch and no release
branch: one person does not need a release train, and the app-store review is
already a gate. A hotfix is a normal PR plus a new release.

**The licence list of the native libraries** is generated by the Gradle task
`androidLicenses` from the release classpath and each library's POM. The texts
are in `apps/mobile/licenses/android/`: `Apache-2.0.txt`, and one file per
library (`<group>.<artifact>.txt` or `<group>.txt`) for any other licence. The
task fails and names the file to add when a text is missing. After a plugin or
library change, run it and commit the result:

```bash
(cd apps/mobile && flutter build apk --config-only)
(cd apps/mobile/android && ./gradlew -q :app:androidLicenses)
```

**What CI proves before merge.** Besides format, analysis, layering and tests,
the `Backend migrations` job starts a fresh Postgres and applies every migration
in order, then runs `supabase db lint`. A migration that does not apply never
reaches `main`, and so never reaches `supabase db push`.

**Secrets per target.** Every hosted value lives on the GitHub environment of
its target, never at repository level, so staging and production can never be
mixed up. The deploy workflow reads `SUPABASE_ACCESS_TOKEN`,
`SUPABASE_PROJECT_REF` and `SUPABASE_DB_PASSWORD` (the ref is kept as a secret
so the hosted project never appears in the public repo); the keepalive and `check-reminder-night` jobs read
`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `staging` and from a separate,
unprotected `production-keepalive` environment (a scheduled run from `main`
meets the `production` branch rule but can't pass its reviewer; both values ship in the
site bundle anyway). Function secrets (`SMS_PROVIDER`, gateway tokens, `BILLING_ENABLED`) are
set once per project with `supabase secrets set --project-ref`. The app's keys
are in git-ignored `.env*` files and end up inside the binary, so anything that
must stay private belongs behind an edge function, never in `.env`. The release
keys of the app are in Infisical (EU cloud), the deploy secrets stay in the
GitHub environments, and `.env` files are for development. A self-hoster needs no
Infisical account: a build takes its values from `--dart-define-from-file`.

### Releasing the app

The owner starts the `android-release` workflow (`codemagic.yaml`) in Codemagic,
on `main`, with two inputs: `version` (`MAJOR.MINOR.PATCH`) and `upload_to_play`
(off by default). The version code is Codemagic's project build number. The
signed app bundle is the build's only artifact. With `upload_to_play` on, the
`release` lane in `apps/mobile/android/fastlane` also uploads it to Play's
`internal` track; listing texts and images are not touched, and a version moves
to another track by hand in Play Console. The first version has to be uploaded
by hand: build with `upload_to_play` off and upload the artifact in Play Console.

If Play refuses a completed release for an app that was never published, set
`SUPPLY_RELEASE_STATUS` to `draft` in Infisical; fastlane reads it. This has not
been tried.

**Codemagic setup.** The application has one variable group, `infisical`, with
three variables marked Secret: `INFISICAL_CLIENT_ID`,
`INFISICAL_CLIENT_SECRET` and `INFISICAL_PROJECT_ID`. No webhook: Codemagic
starts builds on push or pull request only through one, and the workflow has no
`triggering` section. Check in the GitHub repository under Settings > Webhooks
that none points at Codemagic: enabling a trigger in Codemagic's app settings can
add one by itself. The workflow's `main` check guards against a mistake, since
Codemagic reads `codemagic.yaml` from the branch it builds: give access to the
Codemagic application only to people who may hold the release keys.

**Infisical.** The secrets live in the `prod` environment, root folder, of an EU
project (`https://eu.infisical.com`). Codemagic logs in as a machine identity
(Universal Auth) that can only read them.

| Secret | What |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | the upload keystore, base64 |
| `ANDROID_KEYSTORE_PASSWORD` | its password |
| `ANDROID_KEY_ALIAS` | the upload key's alias |
| `ANDROID_KEY_PASSWORD` | the key's password; the same as the keystore's for PKCS12 |
| `SUPABASE_URL` | production; must start with `https://` |
| `SUPABASE_PUBLISHABLE_KEY` | production |
| `POSTHOG_API_KEY` | required: a release is not built without error reports |
| `POSTHOG_HOST` | optional, unset the app uses `https://eu.i.posthog.com`; when set it must start with `https://` |
| `SUPPLY_JSON_KEY_DATA` | Play service account key (JSON); only the upload needs it |
| `SUPPLY_RELEASE_STATUS` | optional, see above |

**Server addresses.** The lane stops before the build when `SUPABASE_URL` or a
set `POSTHOG_HOST` does not start with `https://`, and names the variable, not
its value. Only the lane checks: a build of your own takes any address, so a
self-hosted server on a home network works.

**Raising the build tools.** They are pinned and raised by hand:

- Gradle: `distributionUrl` and `distributionSha256Sum` in
  `android/gradle/wrapper/gradle-wrapper.properties`, the sum from
  `https://services.gradle.org/distributions/gradle-<version>-all.zip.sha256`.
- The PostHog Android SDK: the exact version in `android/app/build.gradle.kts`,
  raised together with `posthog_flutter`.
- `sqlite3`, which brings SQLCipher: the constraint in `pubspec.yaml`, then
  `flutter pub upgrade sqlite3`. The encrypted database tests must pass, and
  `licenses/sqlcipher.txt` must match the new SQLCipher.

After a library change, regenerate the licence list (above). A release build and
`python3 tool/check_release_manifest.py` must both pass.

**On a laptop.** The same lane, after `flutter pub get`, `melos run gen` and
`melos run l10n`:

```bash
cd apps/mobile/android
export BUNDLE_PATH="$HOME/.gem/rewizyta"   # outside the repo: the secrets scan reads ignored folders
bundle install
infisical login --domain=https://eu.infisical.com
infisical secrets-manager run --domain=https://eu.infisical.com --projectId=<project-id> \
  --env=prod --expand=false --log-level=info -- \
  bundle exec fastlane android build version_name:1.0.0 version_code:1
```

The lane writes `release.keystore` and `key.properties`, checks the bundle's
certificate and deletes both files. It refuses to start if either exists. A
version code sent to Play must be higher than any uploaded before. Codemagic
uses its own build number, so a laptop upload must not overtake it.

**On a new laptop** there is nothing to copy. Install Flutter 3.50.0, the Android
SDK, Java 21, Ruby with bundler and the Infisical CLI 0.46.4, then log in.
Flutter builds with the JDK that `flutter doctor -v` shows, not with `JAVA_HOME`;
it must be 21.

**Expand, then contract.** Phones are offline-first and may run a build from a
month ago when a migration lands. Every migration therefore keeps the previous
app release working: new columns get defaults, new tables and functions are
additive, edge functions accept the previous payload shape. Renames and drops
happen in a later release, once the old build is out of the field. This is hard
rule 12 in `CLAUDE.md`.

**Not used, on purpose.** Supabase branching (a preview database per PR) needs
the Pro plan and the GitHub integration; not worth it for one contributor.
`config.toml` is not pushed to hosted projects: it describes the local stack,
and the hosted auth and API settings are set in the dashboard.

**Code review.** CodeRabbit reviews every pull request against `CLAUDE.md`
(`.coderabbit.yaml`). It is free for a public repository and only reads code
that is public anyway, so the EU rule does not apply. It is advisory, not a
required check.

## EU stance

Every hosted dependency, with the EU option chosen and the reason:

| Need | Choice | Why |
|---|---|---|
| Backend | Supabase, `eu-central-1` (Frankfurt); self-host on Hetzner as the fully-EU path | Supabase Inc. is US, but data stays in the EU and the stack is open source |
| Error reports | PostHog EU cloud (Frankfurt), or self-hosted PostHog (2026-12-29) | the same vendor, key and privacy-policy entry as analytics; the app works with the key empty |
| Product analytics | PostHog EU cloud (Frankfurt) | EU ingest host; the app works with the key empty |
| Push | FCM behind an adapter | no EU service delivers reliably on stock Android; the adapter keeps UnifiedPush possible for self-hosters |
| SMS | SMSAPI or SerwerSMS (Poland) | needed for a registered Polish sender name anyway |
| E-mail | Brevo (FR) free plan to start; Scaleway Transactional Email (FR) at volume | EU companies, EU data centres; see "Messaging: start free, swap by config" |
| Static hosting / CDN | Cloudflare Workers static assets | US, but serves static files only: the forms post straight to Supabase, so form data never reaches it. It still sees request metadata (IP address, user agent) in its logs, as any host does; the privacy notice names it. Free with no traffic cap. Bunny.net (SI, about $1/month) is the fully-EU fallback; any static host works |
| DNS / domain | Cloudflare, `rsapps.org` zone | US; DNS only. The domain was already there |
| Source hosting and CI | GitHub Actions | US, but holds code only, no user data |
| Release builds of the app | Codemagic | holds the code and, during a build, the release keys; no user data reaches it |
| Release secrets | Infisical EU cloud | EU region, and self-hostable; holds release keys only, no user data |

Rule for new dependencies: an EU region or an EU company, or self-hostable in
the EU behind an adapter. If none applies, nothing people enter may reach it
(request metadata such as IP addresses is disclosed in the privacy notice).

## Websites

One site, `apps/website`, following `portfolio_rs`: Jaspr in static mode, every
route pre-rendered at build time, no Dart in the browser except where a
component must be interactive. Polish at `/`, English at `/en/` (English from
launch). Self-hosted fonts, no third-party scripts, no cookies, so no consent
banner.

- **Until launch – the waitlist.** The home page is the sign-up page. The form
  posts to the `waitlist-signup` edge function (rate-limited, decoy field),
  which inserts into `waitlist_signups`, sends the confirmation mail and returns
  the promo code. `/potwierdz/` and `/wypisz/` carry the buttons the mail links
  to; `/prywatnosc/` is the privacy notice. The sign-up closes on the launch
  date and the static pages cannot know that date, so the texts of the mail
  pages are true both before and after the launch, and their cards offer no new
  sign-up (the header link to the form, which every page shows until the
  launch, goes away with it). An
  old copy of the form, sent after the sign-up closed, gets 410 `signup_closed`
  and shows that the sign-up has ended and the app is out, with a link that
  loads the home page again. The site has no Supabase key; the
  functions' URLs are public and the table is written only through the
  functions' service role. (The client portal, after MVP, is the first page to
  carry the publishable key, which is public by design; see "Client portal".)
- **The launch flag.** The launch home page is built early and published by a
  setting. `apps/website/lib/components/launch.dart` is the only place that
  reads the two build settings; without `LAUNCHED=true` the site is the
  waitlist one. The deployment passes them from the variables of the target's
  GitHub environment, and fails on a `LAUNCHED` other than empty, `true` or
  `false`; a changed variable needs a new run.

  | Variable | Effect |
  |---|---|
  | `LAUNCHED` | `true`: the home page drops the waitlist hero actions and the form (with its sticky bar) and gains the pricing section (`Pricing.sectionId`); no page's header links to the sign-up; `/pomoc/` swaps its intro and its waitlist questions for the ones about the price, the app and the promo code; every footer also links to `/usun-konto/`. The rest of `/pomoc/`, and all of `/usun-konto/` apart from the footer, is the same in both states |
  | `PLAY_APP_ID` | The app's Google Play application id (an address cannot be passed: `jaspr build` refuses a value with `=`). Set: the hero has a button to the Play page. Empty, while the app has no public page: it says the app is coming to Google Play, with no link |

- **From launch – the app's information and support site.** Not a web version
  of the app (the app is phone-only), but the pages the store listings need:

  | Page | Why |
  |---|---|
  | Home: what the app does, pricing, store badges | Play "Website" and App Store "Marketing URL" (optional in both) |
  | Support (`/pomoc/`): FAQ and a contact address | App Store "Support URL" (required) |
  | Privacy policy, with the sub-processors and the retention table | "Privacy Policy URL" in both stores (required); the Play caller-ID review reads it |
  | Account deletion (`/usun-konto/`): how to delete in the app, and how to ask by e-mail without reinstalling | Play "Delete account URL" in the Data safety form (required for apps with accounts); App Store needs the in-app path only |
  | Terms with the DPA (umowa powierzenia) | The technician is the controller of their clients' data; we are the processor |
  | Client portal, `/klient/` (after MVP) | Not a store requirement; the one client-facing surface, see "Client portal" |

  `/potwierdz/`, `/wypisz/` and `/prywatnosc/` keep their paths, because every
  mail already sent links to them.

Waitlist and website were one site from the start (2026-09-29) rather than two
apps: a second site would have had to take over the domain at launch and carry
the mail pages across.

**Hosting.** Cloudflare Workers with static assets only (no Worker script):
`apps/website/wrangler.jsonc` points at `build/jaspr`, serves `404.html` for
unknown paths and redirects `/potwierdz` to `/potwierdz/`; `web/_headers` sets
the CSP (this origin plus `https://*.supabase.co` for the forms), HSTS and a
year-long cache for the fonts. `.github/workflows/deploy-website.yml` builds
with `FUNCTIONS_URL` derived from the environment's `SUPABASE_PROJECT_REF` and
deploys on the backend's triggers: staging (`staging.rewizyta.rsapps.org`,
`X-Robots-Tag: noindex`) on every merge touching `apps/website/`, production
(`rewizyta.rsapps.org`) started by hand from `main`, after the backend and before the app, with approval. So each site always
talks to its own backend, whose `WAITLIST_SITE_URL` must be that site's origin.

## Client portal

Decided 2026-10-01 (`PRD.md`, "Client portal"): after the MVP, the
technician's clients get a page on the website, `/klient/`, that lists every
technician who services them, with due dates, the next booked visit and the
visit history. It is the one client-facing surface; there is no client app.
This section is the design; nothing of it exists yet. Since M5 every sign-up
gets a data key and a `profiles` row from the `auth.users` trigger, so the
portal has to mark which accounts are technicians when it ships.

**Accounts.** Portal users are ordinary Supabase Auth users without a
technician's profile, so Goal 3 still holds: one technician per account, and a
technician who is also somebody's client signs in to the portal with the same
account. Sign-in is an e-mail one-time code (`signInWithOtp`, then `verifyOtp`
with `type: email`; the magic-link template carries `{{ .Token }}`), not a
link: a link opens in the mail app's own browser, where the PKCE verifier of
the page that asked for it is missing, and fails. The code is typed into the
page that requested it, which always works. Stage 2 adds a password or a
passkey and a phone number verified by SMS code through Supabase's send-SMS
hook, pointed at the same `SmsGateway` adapter, so a self-hoster's gateway
serves it too. The sign-in mail goes through the project's custom SMTP
(Brevo), which the waitlist and the app's auth share; the free plan's daily
cap and Auth's e-mail rate limit (`config.toml`) bound how many codes a day
can go out.

**Linking a sign-in to a client card.** Three sources, all recorded in
`client_links` (`BACKEND_SCHEMA.md`), which the server writes and the phone only
reads:

| Source | How the link is made | Who opted in |
|---|---|---|
| `email` | The technician types the client's e-mail on the card; the first sign-in with that address, or the first page load after the e-mail was saved, claims the card (`portal_claim_links()`). | The technician, per card; the field says what it is for. |
| `invite` | The reminder template contains `{portal}`; the daily job mints a short token per card and renders `rewizyta.rsapps.org/k/#<token>` (the fragment never reaches a server log, as with the mail pages). Whoever opens it and signs in with an e-mail binds that e-mail to the card (`portal_claim_invite(token)`, rate-limited per account). Needs M6. | The technician, by putting the placeholder in the template; the client, by opening the link sent to their own phone. |
| `phone` (stage 2) | The portal user verifies a phone number; every card with that number is claimed. | The technician, through `profiles.portal_enabled` only, which is why that switch exists. |

Clearing or changing the e-mail on a card soft-deletes its `email` links
(trigger); deleting the card hides it (`deleted_at`) and the purge removes the
links with it; `portal_enabled = false` hides every card of that technician at
once. A reassigned e-mail or phone number can show a stranger the previous
holder's due dates; the reminder SMS to that number already carries the same
information, so the exposure is not new, and the privacy notice says so.

**Reading.** The portal never selects from a table. It calls
`portal_overview()`, a `security definer` function for `authenticated` that
claims pending e-mail links, then returns, for each technician with
`portal_enabled` and at least one live link to the caller: business and owner
name, phone, the linked cards with their equipment (service type name,
`last_visit_at`, `next_due_at`), `planned` appointments from today on, and
visits with the labels of what was serviced. Never `price_grosze`, notes, the
address or coordinates, and never anything about another client. No synced
table gets a second RLS policy; the own-rows rule in `BACKEND_SCHEMA.md` stays the
only one. With M5's per-user column encryption, the function is the
second server-side reader of ciphertext after the reminder job and decrypts
with the card owner's key, for linked cards only.

**Writing.** Stage 1 writes nothing of the technician's. Stage 2 adds
`portal_requests` (ask for a date, confirm or cancel an appointment, correct
the contact details): rows the portal user owns, which the technician's app
pulls and accepts or declines with one tap; accepting writes the appointment
or the client change on the phone, through the normal outbox. The phone stays
the source of truth, and the request covers what two-way SMS was meant to do
without a receiving number and without giving up the alphanumeric sender.

**On the site.** `/klient/` and `/k/` are pre-rendered shells with a
`@client` component for sign-in and the overview, `noindex` like the mail
pages. They are the first pages to carry the publishable key and the project
URL, injected at build time like `FUNCTIONS_URL`; the CSP already allows
`https://*.supabase.co`. The calls are three (`/auth/v1/otp`, `/auth/v1/verify`,
`/rest/v1/rpc/portal_overview`), so a hand-written client next to
`waitlist_client.dart` is enough; the pure-Dart `supabase` package is the
alternative if it builds under Jaspr's analyzer pin. The session lives in
`localStorage`, with a sign-out button. Cloudflare still sees request metadata
only; the data goes between the browser and Supabase.

**Deleting.** A portal-only account is deleted from the page:
`auth.admin.deleteUser` and its `client_links`, nothing else, because it owns
nothing else. The technician's card is untouched. The privacy notice gets a
section for the portal account, where we are the controller; the DPA states
that the portal shows a card on the technician's instruction.

## Open source and self-hosting

- The app reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (plus the optional
  PostHog key) from `--dart-define-from-file`, so one build works
  against local, staging or a self-hoster's project.
- `supabase/` is the whole backend: `supabase start && supabase db reset` gives a
  working instance; `supabase functions serve` runs the functions; the SMS and
  e-mail adapters default to the console stubs, so no gateway account is needed
  to develop.
- No proprietary services outside Supabase, the SMS gateway and the mail
  provider. Maps open in the phone's maps app via URL; geocoding (for route
  order) uses the platform geocoder, not a paid API.
- Exporting an account (JSON/CSV of every table) and deleting it are server
  functions, because GDPR requires both and a self-hoster should not have to write them.
- Billing is a single server-side switch (`BILLING_ENABLED`, a function secret
  that has to be set to `true` or `false`). With `false`, `send-pending-sms`
  ignores `paid_until` and the monthly pool, `verify-purchase` is never called
  and no Play products exist;
  every message goes to the self-hoster's own gateway account. The hosted
  service turns it on; the app and the functions are otherwise identical. See
  "Billing" above and `docs/PRD.md`, "Pricing".

## Platform notes

- **Caller card (MVP, M7, Android).** `CallerCardService`, a
  `CallScreeningService`, lets every call through at once and, for an incoming
  call from a client's number on Android 11 or later, draws the card as an
  overlay window (`TYPE_APPLICATION_OVERLAY`) as large as the card, which never
  takes focus.
  It is not an activity: Android puts a full-screen input sink under every
  activity, so on a locked phone the gesture that answers the call never reaches
  the call screen. It is not a full-screen notification either. It needs the
  call-screening role and `SYSTEM_ALERT_WINDOW` (the role grants it from
  Android 11, to an app that declares it), and no call-log or phone-state
  permission. A call from a number in the phone's contacts is screened only
  while the app holds `READ_CONTACTS`.
  - The first run's caller card step asks for both, and only on a tap, on
    Android 11 or later. `CallerCardRole.kt` behind the channel
    `org.rsapps.rewizyta/caller_card_role` (`access`, `request`,
    `openSettings`; `AndroidCallerCardRoleService` in Dart) opens
    `RoleManager.createRequestRoleIntent`; once the role is given the contacts
    are asked through `ContactsService.requestPermission`. After two refusals
    Android may open no dialog. For the role, the phone's default apps are then
    the way; for the contacts, `onboardingCallerContacts`
    (`requestPermissionAgain`) opens the app's own page in the settings. The
    app cannot give the role back: the card is switched off in the default apps too.
  - The client is looked up in Dart, in a second `FlutterEngine` without a view
    (`CallerLookup`), which runs the entry point `callerCard` with the number as
    its only argument, so it works with the app closed. It runs no `bootstrap`:
    no Supabase, no sync, no reporting. It answers once on the channel
    `org.rsapps.rewizyta/caller_card`, method `answer`, with a map of ready
    texts (`name`, and optionally `status` with `tag`, `equipment`,
    `lastVisitLabel` with `lastVisit`, `address`, `clientId` with `openLabel`;
    everything but `name` only when one client has the number), or null for no card. Kotlin ends the engine,
    after the answer or after 10 seconds without one.
  - The lookup opens the encrypted database read-only and never creates a key,
    migrates or writes; a missing file or key or another schema version means no
    card, so after an app update that changes the schema there is none until the
    app has been opened. After the app was killed mid-write there is none either
    until it is next opened, as a read-only open cannot roll the journal back. In a build with a backend it needs a stored session
    whose user is the account the database holds. The database is closed before
    the answer is sent.
  - At most one call is being looked up and at most one has the card
    (`CallerSlots`). A second call takes over the lookup. An open card stays
    until the new call's own client is found, then the new card replaces it; an
    unknown number, a failure or a timeout changes nothing on the screen. A call
    that ends during its lookup gets no card, and one answered during it opens
    as after an answer. The limit: Android reports an end a moment late, so
    when the caller hangs up in the fraction of a second before the card opens,
    it can still appear for up to about half a second (seen in 2 of 40 timed
    runs on the emulator).
  - The card closes on its button, with a new call from a client and when the call ends.
    While the phone rings, the screen turning off closes it too; after the
    answer it does not, as the proximity sensor turns the screen off at the ear.
    The end comes from `ACTION_POST_CALL`, which Telecom sends to the screening
    app as an activity when a call ends (`PostCallActivity`, invisible; it
    neither wakes the phone nor takes the app in front), and from the audio
    mode. A call never answered is also closed after 60 seconds, in case neither
    speaks (a silent ringer leaves the mode normal). A call waiting behind another changes no mode when answered, so its
    card starts as after an answer and has no limit.
  - It can be dragged up and down and remembers the place as a share of the
    screen height, upright and sideways apart. After the answer it shrinks to a strip (`AfterAnswer`, the
    default `STRIP`, a tap opens it) or stays whole (`FULL`); in debug builds a
    long press on the app's name switches the two.
  - On an unlocked phone the open card of one client ends with a button, outside
    the part that scrolls, with the text of `callerCardOpen`; the strip has none.
    Locking has no broadcast, so the half-second poll of the call also reads
    `isKeyguardLocked` and draws the card again; the tap reads it once more.
    A tap starts `MainActivity` by its class, with the client's id in the extra
    `clientId`, and only then closes the card: Android 15 lets an app start a
    screen from the background only while its overlay is visible. The intent has
    the launcher's action and category and `CLEAR_TOP` with `SINGLE_TOP`, so the
    running activity takes it and no second one (with a second engine) is made.
    The call goes on.
  - `MainActivity` is exported, so the extra is not trusted: nothing but a UUID
    is taken, in Kotlin and again in Dart, and a request only shows a screen.
    The embedding's own extras are not read either, as `MainActivity` overrides
    their getters: `dart_entrypoint`, `dart_entrypoint_args`, `route`,
    `cached_engine_id`, `cached_engine_group_id`,
    `destroy_engine_with_activity`, `enable_state_restoration` and
    `background_mode`; Flutter deep linking is off, and so is the `--route` of
    `flutter run`. Debug and profile builds still read engine flags from extras,
    which `flutter run` needs, and the app bundle path of an `ACTION_RUN` intent;
    a release build ignores both. The activity keeps the id until Dart
    calls `take` on `org.rsapps.rewizyta/open_client`, and afterwards calls
    `open`; a restarted activity and a return from the recent apps repeat their
    old intent, which is ignored. `OpenClientRequests` pushes the client card
    only while the session gate is ready (there is none without a backend), drops
    the request otherwise, and does nothing when that card is already on top.
    The id is never logged.
  - Android hides overlays over Settings, permission dialogs and other screens
    that ask for it (the emulator's contact editor does); the heads-up call
    banner lies over a card dragged under it. In landscape the card starts at the
    bottom edge, below the banner.
  - Play review needs the privacy policy URL and a declaration form. iOS gets no
    overlay; CallKit's caller-ID directory extension can show a label at most.
- **Background sync** (Android only, in
  `apps/mobile/lib/app/integrations/background_sync.dart`; reminders are sent
  by the server, so they never depend on it).
  - WorkManager runs the task in an engine of its own, possibly in the process
    of a running app. Only one of the two syncs, and the app comes first. Each
    publishes a port in `IsolateNameServer` before it looks for the other's.
  - The task asks the app. An answer within 2 seconds means the app runs its
    own `sync()` once it has started, and the task only waits for it. Without
    one the task starts Supabase, the container and `AuthService`, and with a
    session runs one `sync()`: no `SyncService.init`, no PostHog. It always
    reports success; the next period is the retry.
  - A starting app asks a running task to stop before it touches Supabase or
    the database, and waits at most 3 seconds; without an answer it goes on and
    forgets the task's port. The task starts nothing more, drops what the
    server answers from then on, closes its Supabase client at once, which
    does not wait for a request on the wire (the server may still carry it
    out), then closes the database and answers. The same path runs when Android
    stops the task.
  - So a late push answer never removes the mark of an account deletion the app
    sends meanwhile. A request that was already on the wire is the server's to
    handle: its rows go with the account, or are rejected once it is gone.
  - A stop can land while the session's refresh token is being exchanged.
    Because the client is closed before the run is waited for, the late answer
    is not stored, so it cannot bring back a session the app signed out of or
    write over the next one. The server then has a new token and the phone
    still the old one. Supabase answers a retry
    with the parent of the active token by returning the active one, so the
    next refresh recovers
    ([sessions](https://supabase.com/docs/guides/auth/sessions), "refresh token
    reuse detection"; its reuse interval is 10 seconds by default).
  - Android promises no time: at most every 15 minutes, and only while the
    conditions hold. What battery savers, the savers some makers add, standby
    and a restart do to it has not been checked on a real phone.
  - The caller card runs in a third engine. It registers no port and opens the
    database read-only with a 1-second lock wait, so a background write can at
    worst make it show no card.
  - iOS runs nothing in the background.
- **Contacts** go through the system picker behind `ContactsService`. Android
  needs `READ_CONTACTS` for the picked contact's phone and address, asked on
  the first tap of `clientFormPickContact` or on the first run's caller card
  step, never at start; iOS hands them over without a permission. The contact import reads the whole contact book on the
  phone and stores only the ticked contacts; for it iOS asks for permission
  too (`NSContactsUsageDescription`). The device contact id is not stored.
- **Push** needs `POST_NOTIFICATIONS` on Android 13+; asked in onboarding, never
  on first launch.
- **Android permissions and exported components.** `tool/check_release_manifest.py`
  holds both lists, each permission with its reason and each component another app
  can reach with the permission that guards it, and compares them with the merged
  manifest of a release build, so what a plugin adds counts too. It also checks
  that backup stays off. `check-android-release.yml` runs it after its build; a
  deliberate change is a change to the list in the same pull request. The app
  asks for `INTERNET`, `READ_CONTACTS`, `SYSTEM_ALERT_WINDOW`,
  `ACCESS_NETWORK_STATE`, `WAKE_LOCK` and `RECEIVE_BOOT_COMPLETED`, and for
  `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, which androidx declares for the app
  itself. The build values the app reads are listed the same way in
  `apps/mobile/test/app/config/build_values_test.dart`; each one can be read out
  of the installed app, so each must be fit to be public.
- **Only a real phone can show** (for the owner, before launch, on at least one
  Samsung and one Xiaomi, and a third maker if there is one):
  - background sync: edit a client, close the app before it syncs, and look for
    the change on the server after an hour, overnight, after a restart, and with
    the maker's battery saver on;
  - the caller card: whether the phone offers the call-screening role, whether the
    role also grants the overlay there, and whether the card shows over the maker's
    own call screen, with the app closed for a day;
  - the caller card with two SIM cards and during a second call.
- **No device backup of app data.** `android:allowBackup="false"`: Auto Backup
  would copy the local database (clients' personal data) to the user's Google
  account, and the server restore is the backup path (APP_FLOW, "Lost phone").
  On Android 12+ some vendors still run a device-to-device transfer, so
  `res/xml/data_extraction_rules.xml` also excludes every domain from cloud
  backup, device transfer and the transfer to an iPhone (Android 16 QPR2 and
  later; a kind of transfer with no section takes everything): the database and
  the keystore plugin's preferences must not arrive on a phone that lacks the
  Keystore key.
  The auth session (access and refresh tokens, PKCE verifier) lives in the
  platform keystore through `SecureAuthStorage` (`flutter_secure_storage`), not
  supabase_flutter's plain SharedPreferences; on iOS its keychain items are
  `first_unlock_this_device`, so no iCloud or device backup carries them.
  The database key (`database.key`) lives in the keystore next to the session,
  with the same options. On Android `resetOnError` is off, so a keystore
  failure never wipes the stored values.
- **A lost database key.** When the stored key is missing or does not open the
  file, the app deletes the file and starts an empty database. Before the delete
  it writes `database.reset` to the keystore, from whichever engine opens the
  database (the app or the background sync). The app's own engine reads it at
  start and on each return: it reports a `DatabaseResetException` (the type
  only) and, in a build with a server, shows the `databaseResetNotice` dialog,
  removing the mark when the technician closes it. Without a server there is
  nothing to load again, so only the report is sent. A first install, a sign-out
  and an account switch keep or create the file without deleting one, so they
  set no mark.
- **The database file can have more than one connection**, and each waits up to
  five seconds for another's lock before it fails. On Linux and in debug builds
  on Android the wait can end much sooner (likely because the Dart profiler's
  signals cut SQLite's sleep short), and a release build has not been checked.

## Decisions log

| Date | Decision | Why |
|---|---|---|
| 2026-09-28 | Supabase over Firebase | SQL + RLS + Docker local stack suits an open-source, self-hosted backend. |
| 2026-09-28 | Android first | Caller card and background sync are Android-only or Android-better; that is where the users are. |
| 2026-09-28 | Server-side SMS, daily materialisation | Reminders must not depend on the phone being on. |
| 2026-09-28 | LWW on `updated_at`, pull cursor on `server_updated_at` | Single user; clock-skew-safe pulls. |
| 2026-09-28 | Melos + pub workspace; Jaspr sites outside the workspace | `jaspr_builder` pins an older `analyzer` than drift codegen. |
| 2026-09-28 | flutter_bloc + Equatable + manual get_it in layer-first packages; Riverpod, freezed and feature-first dropped | Same conventions as Bodyspace / Catalyst Voices; no codegen for state; the layer boundary is a pubspec, not a folder. |
| 2026-09-28 | leancode_lint, latest Dart syntax (primary constructors, declaring parameters), page width 100, trailing commas preserved | Strict, maintained in Warsaw, analyzer-plugin based (no custom_lint, so no melos conflict); the author wants to track the newest Dart/Flutter. |
| 2026-09-28 | Adapters for reporting, analytics and push with no-op defaults | Self-hosters build without accounts; vendors are swappable; tests never touch an SDK. |
| 2026-09-28 | EU first: Supabase Frankfurt, Sentry EU / GlitchTip, PostHog EU, Scaleway mail, Bunny/Hetzner hosting | Compliance and the author's preference; FCM is the one non-EU exception, behind an adapter. |
| 2026-09-28 | Free tier only for dev/staging, kept awake by a scheduled keepalive; production on Pro or self-hosted | A paused project stops the reminder jobs. |
| 2026-10-19 | Production on the free tier too, kept awake by the same keepalive, until reminders ship | Only the waitlist runs on it yet; Pro isn't worth $25/month for that. |
| 2026-09-28 | Own mailing list with double opt-in and one-click unsubscribe; promo code per sign-up | GDPR consent trail without a marketing vendor owning the list. |
| 2026-09-28 | Trades and service types per user, seeded from a Dart default catalogue | Works offline on first run, fully editable per user, self-hoster edits one file. |
| 2026-09-28 | Day planning from user settings (slots, hours, speed, home), haversine distances, fixed vs flexible stops | Configurable without a routing API; still nearest-neighbour on the phone. |
| 2026-09-28 | No end-to-end encryption; per-user data key in Supabase Vault + column encryption (MVP since 2026-12-02, first planned for V1), 30-day purge with tombstones, hard delete on account deletion | Server-sent SMS needs plaintext at send time; per-user keys are the strongest measure that keeps the promise. |
| 2026-09-28 | MIT licence | Simplest for adoption and contributions. |
| 2026-09-28 | Free app; "Przypomnienia" sold in-app through Google Play Billing as one-time passes (12 months, 1 month) plus 200-SMS top-ups, 300 SMS/month fair use, verified by `verify-purchase` | Charges only for what costs money and matches the market's flat-with-SMS norm. Play's 15% buys one-tap purchase, restore, refunds, Google as merchant of record (no customer invoices) and the iOS path; a 0% web checkout would force the app to stay silent about buying. One-time products because BLIK on Play is one-time only and there is no subscription lifecycle to handle. Self-hosted is the same app with billing off. RevenueCat deferred until an App Store path exists. |
| 2026-09-28 | Waitlist collects e-mail and an optional trade | One tap sizes the segments and picks which default catalogue to polish first. |
| 2026-09-29 | Waitlist asks seven one-tap questions (trade, client count, phone platform, current records, how reminders are sent, clients lost, willingness to pay) plus an optional call-back number | Answers decide what to build first (Android or iPhone, which trades, whether the price holds) before any app code exists. Stored as option keys in `answers` jsonb; `trade` stays for the older payload. |
| 2026-09-30 | Site on Cloudflare Workers static assets, DNS at Cloudflare (`rewizyta.rsapps.org`); mail stays on Brevo | Free with no traffic cap, and the DNS was there already. A US company is acceptable because form data never reaches a static host; it sees request metadata only, which the privacy notice discloses. Firebase Hosting was rejected for its free daily transfer cap (about 1,200 first visits); Bunny/Hetzner stay the fully-EU fallback. Mailgun EU (100 mails a day free) and MailerLite (no API sending on free) were looked at and not taken. |
| 2026-09-28 | Trunk-based git: protected `main`, squash-only PRs, `v*` tags as releases; staging deploys on merge, production on tag with approval | One contributor, an app-store gate already exists, and a `develop` branch would only add merges. |
| 2026-09-28 | Migrations must keep the previous app release working (expand, then contract) | Offline-first phones lag the server by weeks. |
| 2026-09-28 | No hosted secrets manager; `.env` files, GitHub environment secrets and Supabase function secrets | Doppler is US-hosted and would be a fourth account for self-hosters; the app's keys ship in the binary anyway. |
| 2026-09-28 | CodeRabbit on every PR, advisory only | Free for open source; a second reviewer for a one-person project; the repo is public so no EU concern. |
| 2026-09-28 | Two-way SMS stays in "Later"; reminders carry `{telefon}` | A receiving number is a fixed monthly cost, but an alphanumeric sender cannot receive replies, so two-way costs the `KOMINIARZ` branding. |
| 2026-10-01 | Client portal on the website after MVP, in two stages: e-mail code sign-in and a read-only list of the client's technicians, due dates and visits; then an account with phone verification and requests the technician accepts in the app | Replaces "no client-facing portal": the client-side half of "no client gets lost", a selling point, and a way in for technicians invited by their clients. Portal users are plain Auth users without a profile; links live in `client_links`, reads go through `security definer` functions, so no synced table gets a second RLS policy and the phone stays the source of truth. A web page, not an app, so the store listings are untouched. |
| 2026-12-02 | The MVP also takes first-run onboarding, the Android caller card (since 2026-11-24), per-user column encryption with SQLCipher on the phone, and a security audit before launch; billing stays V1 | The caller card is what sets the app apart (PRD, "Pricing"). Encrypting columns before the first real row syncs is far cheaper than migrating live plaintext that last month's build must survive. The audit has to come before real client data does. |
| 2026-12-29 | Error reports go to PostHog, not Sentry or GlitchTip | PostHog is planned for analytics anyway: one vendor, one key, one entry in the privacy policy. |
| 2026-12-30 | The app is released through Codemagic and fastlane, Android first, started by hand from `main` | Bodyspace, the owner's other app, already ships this way. |
| 2026-12-30 | Production releases of the backend and the website start by hand (Run workflow) from `main`, not from a `v*` tag; order: backend, website, app | Only merged and checked code can reach production; the owner's approval on the `production` environment stays. |
| 2026-12-30 | The app's release keys are in Infisical (EU cloud); deploy secrets stay in the GitHub environments, `.env` files are for development. Replaces "No hosted secrets manager" of 2026-09-28 for the app release | Codemagic and a laptop read the same keys, nothing is copied between machines, and Codemagic holds only a read-only login. EU region and self-hostable; a self-hoster does not need it. |
