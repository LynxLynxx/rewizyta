# Rewizyta – Implementation plan

## Contents

- [M0 – Repository and design (done)](#m0--repository-and-design-done)
- [M1 – Local data layer](#m1--local-data-layer)
- [M2 – Clients](#m2--clients)
- [M3 – Visits and due list](#m3--visits-and-due-list)
- [M4 – Booking and Today](#m4--booking-and-today)
- [M5 – Backend and sync](#m5--backend-and-sync)
- [M6 – SMS reminders](#m6--sms-reminders)
- [M7 – Settings, onboarding and integrations](#m7--settings-onboarding-and-integrations)
- [M8 – Waitlist site and mailing](#m8--waitlist-site-and-mailing)
- [M9 – Product website](#m9--product-website)
- [M10 – Security audit](#m10--security-audit)
- [V1 (after MVP ships)](#v1-after-mvp-ships)
- [Client portal (after MVP)](#client-portal-after-mvp)
- [Later](#later)

Milestones in build order. Each one is meant to be a working, testable slice.
Tick items as they land; add a short note when a decision changes.

The MVP is M1–M7, M10 and the launch items of M8 and M9; V1 starts after it
ships. Moved into the MVP from V1: the Android caller card (2026-11-24),
first-run onboarding, per-user column encryption, SQLCipher on the phone and
the security audit (2026-12-02).

## M0 – Repository and design (done)

- [x] Monorepo with Melos: `apps/mobile`, `packages/rewizyta_*`, `apps/waitlist`, `apps/website`, `supabase/`.
- [x] Stack switched to flutter_bloc + Equatable + manual get_it, layer-first packages (2026-09-28).
- [x] `leancode_lint` through one root `analysis_options.yaml`; `melos run layering` audit.
- [x] First vertical slice (`Client`) in every layer with tests, as the template for M1+.
- [x] Adapter interfaces + no-ops for analytics, crash reporting, push.
- [x] `README.md`, `CLAUDE.md`, `docs/PRD.md`, `docs/TRD.md`, `docs/BACKEND_SCHEMA.md`.
- [x] Docs renamed to PRD / TRD / BACKEND_SCHEMA / IMPLEMENTATION_PLAN; `docs/APP_FLOW.md` and `docs/DESIGN_BRIEF.md` added (2026-10-06).
- [x] App theme from the design tokens: hand-built `ColorScheme`, component themes, `AppColors` status pairs, `AppRadius`, bundled IBM Plex; dark theme dropped until designed (2026-10-06).
- [x] CI skeleton, keepalive workflow + `keepalive()` migration, MIT licence, `CONTRIBUTING.md`, `SECURITY.md`, code of conduct, issue and PR templates, `.env.example`.
- [x] Environments: `supabase/config.toml` committed, `Backend migrations` CI job, `deploy-supabase.yml` (staging on merge, production on `v*` tag with approval), `staging` / `production` GitHub environments, `.coderabbit.yaml` (2026-09-28).
- [x] `main` protected by a ruleset: PR required, the five CI checks required, squash-only, linear history, no force-push; Dependabot for the GitHub Actions (2026-09-28).

## M1 – Local data layer

- [x] drift tables for every entity in `docs/BACKEND_SCHEMA.md` (`trades`, `service_types`, `equipment`, `visits`, `visit_items`, `appointments`, `reminders`, `devices`, `sync_state`, `app_settings`); `clients` brought up to the documented columns (`address_line`, `postal_code`, `lat`/`lng`, `contact_id`). Foreign keys enforced and deferred to commit, enums as snake_case text, calendar days as `YYYY-MM-DD` (2026-10-01). `profiles` waits for M5: its key is the auth user id. `client_links` and `clients.email` belong to the client portal.
- [x] Equatable models + DTOs + repositories per entity, following the `Client` slice; `OutboxWriter.upsertSynced` writes the row and its outbox entry in one transaction, replacing a pending entry for the same row (2026-10-01).
- [x] Default catalogue in `rewizyta_models` (`TradeTemplate` → `ServiceTypeTemplate` enums) and `CatalogService.copyDefaults` that copies the picked trades into the user's rows with `template_key` and no name (the UI localizes the enum through `localizedName(context.l10n)` until the user renames the row; `name` is nullable, a check requires a name or a template), for onboarding and "restore defaults" alike (restores soft-deleted templates, skips existing ones). No suggested prices: `default_price_grosze` stays null until the user sets one (2026-10-06). A second phone that seeds before its first pull used to create other ids for the same `template_key` (code review FINDING-17); since M5 a default copied while signed in gets UUID v5 of its `template_key` in the user's id, so both phones write the same rows and converge under last-write-wins (v4 without a session). While signed in, nothing is copied until the first pull has finished, because a seed carries a newer `updated_at` than the account's renamed or re-cycled defaults and would win over them: `ensureDefaults` waits, `copyDefaults` ("Przywróć domyślne") throws `CatalogNotSyncedException` ("Twoje dane jeszcze się pobierają…"), and the first pull seeds a new account's catalogue itself. Visit items get UUID v5 of the equipment id in the visit id for the same reason (`unique (visit_id, equipment_id)`) (2026-12-03).
- [x] Due-date recompute in the services, inside one `TransactionRunner.run` with the writes that cause it: `VisitsService` (`saveVisit` ticks, unticks and restores items; `deleteVisit`), `EquipmentService.saveEquipment` (a new service type moves the dates), `CatalogService.setCycle` (all equipment of the type). They share an internal `DueDateUpdater` that reads `VisitsRepository.lastDoneAt`, applies `nextDue` and saves only equipment whose caches changed (2026-10-22).
- [x] Repository tests on `NativeDatabase.memory()` (2026-10-01), service tests with mocktail (2026-10-22).
- [x] `TransactionRunner`, the catalogue, equipment and visit repositories and their services registered in `dependencies.dart` (2026-10-22). Reminders, devices, settings and sync state wait for the services that use them.
- [ ] SQLCipher for the local database (`sqlcipher_flutter_libs` with drift) behind a setting, key in the platform keystore (moved from V1 on 2026-12-02; `BACKEND_SCHEMA.md`, "Personal data, encryption and retention").
- [ ] Before the first release: snapshot drift schema v1 with `make-migrations` (see `BACKEND_SCHEMA.md`, "Migrations").

## M2 – Clients

- [x] List with search (name and address without diacritics, phone digits whatever the spacing), detail, add/edit form with inline validation, soft delete with "Cofnij". `ClientsService.watchClients` sorts with `comparePolish` (`rewizyta_models`), because SQLite's `ORDER BY name` puts Ł, Ś and Ż after Z; the service turns a typed phone (`601 234 567`, `0048…`) into E.164. The card pops with `true` after a delete and the list offers the undo; the add form pops with the new id and the list opens the card, because go_router's `pushReplacement` never completes the original `push` (2026-10-22).
- [x] End-to-end tests with Maestro: `apps/mobile/.maestro/clients.yaml` (add, card, edit, delete, undo, search), `melos run e2e` locally, `.github/workflows/e2e.yml` on an Android emulator for app changes, not a required check; Maestro's analytics off, no Maestro Cloud (2026-10-22). Each journey that lands adds a flow.
- [x] Equipment on a client, each with a service type from the user's catalogue. The form's "Ostatnia wizyta" is saved as a visit with that equipment ticked (`VisitsService.saveVisit`), never typed into `last_visit_at`, so the caches stay derived; rows with the same date share one visit. `ClientsService.saveClientWithEquipment` writes the client, the equipment and the visits in one transaction. A saved last visit is read-only on the form, because a typed date could only add a visit and an earlier one would not move it; it is corrected in the client history (M3). Status tags on the list, the card and each row follow the rule in `DESIGN_BRIEF.md`, a client's being that of its earliest due equipment. `CatalogService.ensureDefaults` copies the whole catalogue the first time the form opens, standing in for onboarding's trade picker (M7) (2026-11-04).
- [x] Import from phone contacts, paste a number. "Wybierz z kontaktów" on the new-client form opens the system picker (`flutter_contacts` behind `ContactsService`, `FlutterContactsService` in `app/integrations/`) and fills the name, the phone (mobile first) and the address, replacing what was typed. Android asks for `READ_CONTACTS` on the first tap; a refusal says so and leaves the fields to type. Only the picked contact is read and its device id is not stored. Pasting a number already worked; the service now also drops the invisible direction marks a number copied from a messenger carries. The bulk "Import z kontaktów" sheet moves to onboarding (M7) (2026-11-12).
- [x] Phone formatting (E.164 in, Polish display out – `formatPhone`), call and SMS via `url_launcher`: Zadzwoń and SMS on the card open the system dialer and messaging app (`tel:` / `sms:`), with a snackbar when nothing takes the link. No `<queries>` in the manifest, because nothing calls `canLaunchUrl`. The SMS button turns into the server-sent SMS sheet in M6 (2026-11-11).

## M3 – Visits and due list

- [x] Record a visit: the "Zapisz wizytę" sheet from a sticky button on the client card. Every piece of equipment is ticked and the date is today, so the usual visit is one tap; the date (`DD.MM.RRRR`, not in the future), an optional price in zł (`parseMoney` → grosze) and a note are editable, with a live "Następny przegląd" for what is ticked. `VisitFormCubit` saves through `VisitsService.saveVisit`, which recomputes the due dates in the same transaction. The price is not prefilled yet: `default_price_grosze` stays null until the service-type editor (M7) can set it. Dziś's next-stop card opens it for that stop's booking (2026-11-30).
- [x] Due list (Terminy, `/due`): "PO TERMINIE" (most overdue first) and "NAJBLIŻSZE 60 DNI" (soonest first), a client per row with its earliest status tag, town and the due service types, and "Dzwoń" (`tel:`). `DueCubit` combines the clients, equipment and service-type streams like the client list; clients due later stay on Klienci with their tag, as in `APP_FLOW.md`. The first tab shell (`StatefulShellRoute.indexedStack`, untyped, wrapping each feature's typed `$appRoutes`): Terminy · Klienci, text tabs on a Material `NavigationBar` (the accent bar is the destination icon, the pill indicator transparent; Maestro matches a tab as `"(?s)Terminy.*"`, because the bar merges "Karta 1 z 2" into its label); the client card and the forms sit on the root navigator above it. Dziś has since become the first tab and the start screen (2026-11-30). The subtitle's "· SMS-y idą same" waits for M6 (2026-11-11).
- [x] Client history: "HISTORIA" on the card, every live visit newest first with its date, the work done (soft-deleted equipment still named), the price and the note; "Nie ma jeszcze wizyt…" when empty. A tap opens the visit on the "Zapisz wizytę" sheet ("Wizyta"), prefilled, to correct the date, the work, the price or the note (`saveVisit` with the id, keeping its appointment) or "Usuń wizytę": a soft delete whose "Cofnij" on the card calls `VisitsService.restoreVisit`; both recompute the due dates. Ticked items of equipment deleted since have no chip and stay ticked. Reminder and appointment rows join the history with M6 and M4 (2026-11-11).

## M4 – Booking and Today

- [x] Book appointment (day + hour), statuses. "Umów termin" on the client card opens `BookingSheet` (`useRootNavigator`, so Terminy can open it too): a week of days with "{n} wiz." / "wolne", the free hours, a "Klient chce dokładnie tę godzinę" switch (`is_time_fixed`) and "Umów na {day}, {time}"; "Zmień termin" moves the one open booking (`route_position` cleared), "Odwołaj wizytę" cancels it. The hours come from `freeSlots` in `rewizyta_models` (`slot_minutes` grid inside the working hours, overlap by interval, `slots_per_day` capacity, passed hours dropped); `PlannerSettings.slotMinutes`, `AppointmentsService` (`book`, `setStatus`, `watchOpenBooking`), `DayPlanService.watchDays`, `AppointmentsRepository.findByClient`. `VisitsService.saveVisit` marks the booking done in its transaction (the named one, or a new visit's planned appointment of that day); deleting the visit puts it back to planned. Not yet: the full-day override, appointment rows in the history (2026-11-12). The no-show control is "Nie było klienta" on Dziś's next-stop card (2026-11-30).
- [x] Due list rows show "umówiony pn 29.09, 09:30" for a planned appointment from today on (the "booked" flag); the 'Umów termin' sheet opens from the row. The shared `BookingTag` sits next to the status tag; each row has an "Umów termin" / "Zmień termin" button (also without a phone) that opens `BookingSheet` over Terminy. `AppointmentsRepository.watchPlanned` feeds `AppointmentsService.watchOpenBookings` (each client's open booking, the same rule as the card), the fourth stream `DueCubit` waits for. Booked clients keep their place and count; recording the visit takes them off the list (2026-11-24).
- [x] Today screen (day plan) and week view. Dziś (`/today`) is the first tab and the start screen; back on another tab's root goes to Dziś (`PopScope` in `AppShell`). Dzień: a 7-day strip (today plus six, a dot on days with visits), the "N klientów po terminie bez umówionej wizyty" banner → Terminy, today's next stop as the card (Zadzwoń, Zapisz wizytę for that booking, "Nie było klienta" with "Cofnij"), the other stops as rows with "zrobione" / "nie było" tags, a drag handle on every stop (no long-press drag; the list's move actions for screen readers), "Ułóż trasę najkrócej" when the order would change, "Wszystko zrobione." and "Wolne." + "Otwórz terminy". Tydzień: a card per day, a tap opens it in Dzień. `TodayCubit` waits for five streams (`DayPlanService.watchDays`, clients, equipment, service types, open bookings) and returns to today on resume after midnight. No km figures and no Dojazd yet (geocoding, maps); planned appointments from past days are not shown and stay planned (2026-11-30).
- [x] `DayPlanService`: capacity from `slots_per_day`/hours, haversine distances with road factor, nearest-neighbour order that keeps `is_time_fixed` stops, `route_position` persistence, drag-and-drop in `manual` mode. The rules are pure Dart in `rewizyta_models` (`roadKm`, `DayPlan` with legs, total km, travel and visit minutes, slots left, the working-hours fit and `optimised()`); `DayPlanService` reads the day (`watchDay`, appointments joined with their clients) and writes the order (`optimiseDay`, `reorder`), each in one transaction that saves only the rows whose `route_position` changes. `PlannerSettings` holds the schema defaults until `profiles` reaches the phone (M5) and gets an editor (M7). The Today screen added the drag handles and the Today and week widgets; there is no route-mode field: dragging writes the order and "Ułóż trasę" re-optimises on demand (2026-11-30).
- [x] Geocode the client's address on save (platform geocoder) so the planner has coordinates, and show the km on Dziś (the subtitle's "ok. {km} km", a row's "{km} km", the week cards' km and "Ułóż trasę najkrócej · {x} km mniej"). `ClientsService.locateClients()` looks up every live client with an address and no coordinates through `GeocodingService` (`PlatformGeocodingService` over the `geocoding` plugin: Android's `Geocoder`, iOS's `CLGeocoder`, Polish results, a 10 s timeout) and saves them as an ordinary edit (bumped `updated_at`, synced). Triggers, never awaited: a client form save, Dziś opening and every resume; one run at a time, and a run re-reads until no candidate is left. The query is the address only (`ul. Polna 3, 37-100 Łańcut`), never the name, phone or note; no ", Polska", because with it an address the geocoder can't find comes back as the middle of Poland. No match, or a match outside Poland's bounding box, skips that client and address for the session (a new address or a restart retries); an unavailable geocoder (offline, none on the device, timeout; iOS reports a plain no-match this way too) skips that client for the run and the next trigger retries it; the write re-reads in one transaction and is skipped if the client was deleted, located or re-addressed meanwhile. `DayPlan.routeKm` is the total only when every stop is located and there is a leg (null otherwise); the saving is `routeKm` minus the optimised `routeKm`, shown from 0.05 km. A planned row shows its leg; done and no-show rows keep their tags; the next-stop card shows no km. Until a home exists (M7) the first stop has no leg, a one-stop day no km, and the total is the legs between stops (2026-12-02).
- [ ] Booking proposals: days with a free slot whose stops are closest to the client.
- [ ] Open a stop in maps; show "~km, ~min" between stops.

## M5 – Backend and sync

- [ ] Supabase project in `eu-central-1`; migrations for every table, RLS forced, `sync_push` / `sync_pull` RPCs. `sync_push` enforces the server-owned `reminders` columns, and the phone's pull skips and reports a row it cannot decode (an unknown enum value, a `template_key` from a newer catalogue included) instead of storing it (`BACKEND_SCHEMA.md`, "Principles" and "Sync support in Postgres").
- [ ] Per-user data key in Supabase Vault, `pii_encrypt`/`pii_decrypt`, encrypted personal-data columns, key drop on deletion. Built with the tables and `sync_push`/`sync_pull`, so the columns are encrypted from the first synced row and never need a migration of live plaintext (moved from V1 on 2026-12-02; `BACKEND_SCHEMA.md`, "Personal data, encryption and retention").
- [x] Auth in the app: e-mail + password; the sign-up confirmation and the password reset by the 6-digit code from the mail, typed on Logowanie (`/sign-in`; `verifyOTP`, no magic link, no deep links: deletion re-enters the password). `AuthApi` in `rewizyta_services` (`NoopAuthApi`; `SupabaseAuthApi` in `app/integrations/` maps GoTrue's errors to `AuthFailedException`), `UserSessionObserver`, `AuthService` (validation with `auth_rules.dart`: 8-character new passwords, 6-digit codes), the app-wide `SessionCubit` and `SignInCubit`. The gate: with a backend, no persisted session redirects to Logowanie and a session leaves it for Dziś (`AppRouterFactory.create(session:)`, `refreshListenable`); the session is the one supabase_flutter restores from the phone, so an offline start with an expired token opens Dziś, and only a sign-out from the server (a revoked refresh token, a deleted user) sends back. A reset's recovery session stays out of the gate until the new password is saved. The session and the PKCE code verifier live in the platform keystore (`SecureAuthStorage` over `flutter_secure_storage`, iOS `first_unlock_this_device`), and `android:allowBackup="false"` keeps app data out of Auto Backup. Without a backend there is no gate and no session. Polish confirmation and recovery templates in `supabase/templates/`, wired in `config.toml` with confirmations on and an 8-character minimum. Not yet: "Wymaga internetu" disables nothing (it is the error on submit until a connectivity observer exists); a check against a running GoTrue (2026-12-03).
- [ ] Hosted auth settings by hand on staging and production: custom SMTP through Brevo (the M8 item below), the two templates and subjects, confirm e-mail on, OTP length 6 and expiry 1 hour, minimum password length 8 (`TRD.md`, "E-mail: auth, waitlist and unsubscribe").
- [ ] Profile (`profiles`, keyed by the auth user id). The phone's side: a local `profiles` table mirroring every pulled column (`work_start`/`work_end` as the `time` text), `ProfileDto` and `ProfilesRepository.watch()`, filled by the pull; nothing on the phone edits it or reads it yet (2026-12-03).
- [x] Signing in as a different account on a phone that still holds another account's local rows: wipe (`SyncRepository.wipe()`: every synced table, the outbox, `sync_state` and the account's progress keys in `app_settings`, in one transaction with the new `user_id`), at once when nothing is unsent, after "Usuń i kontynuuj" on Przywracanie otherwise (`SyncFailure.otherAccount`, `SyncService.wipeOtherAccount()`); "Wyloguj" keeps them (`AuthService.signOut()`, offline too). Not yet: the previous account's `devices` row keeps this phone's push token until the devices upload handles it (2026-12-03).
- [x] `SyncApi` (Supabase impl + no-op) in the network tier; `SyncService`: outbox push, incremental pull, last-write-wins, connectivity and app-start triggers; `SyncStatusObserver`. `SupabaseSyncApi` calls `sync_push` / `sync_pull` through PostgREST with a 60 s timeout and maps failures to `SyncFailedException` (offline, unauthorized, server); `SyncRepository` pages the outbox parents first, acknowledges by outbox id, keeps rejected rows with `attempts`/`last_error`, and stores pulled rows newer than the local copy and stale rows from the push without outbox entries, skipping and reporting what it cannot store (an unknown value or table, a local constraint, a row whose parent was skipped), and naming the equipment whose due dates the stored rows move, which `SyncService` recomputes in the same transaction; `SyncService.sync()` runs push then pull, one run at a time, while signed in and only for the account that first synced, on start, sign-in, the connection returning and 2 s after a local write, retrying failed runs from 5 s to 5 min; `SyncStatusObserver` holds the pending count, the running flag, the last sync and the last error (`TRD.md`, "Offline-first sync"). Not yet: the periodic background run (`workmanager`), the offline banner, a run against the real RPCs (2026-12-03).
- [x] `devices` upload from `PushNotificationsService.onTokenRefresh`. `DevicesService` (started from bootstrap) writes this phone's row through the outbox while signed in, at sign-in and on a token refresh, only when there is no live row with the current token, and never for another account than `sync_state.user_id`. The id is `UUID v5(user id, sync_state.device_id)`, the phone id minted on first use, so another account gets another id, and its row once the phone belongs to it. Not yet: a token (the no-op adapter issues none until FCM, M7, which also sets `push_provider`), `app_version` and `last_seen_at`, and anything on sign-out: the server row stays live while signed out until the sign-out slice deletes the token at the vendor or pushes a soft delete before the session ends (`BACKEND_SCHEMA.md`, "devices") (2026-12-03).
- [x] Restore-on-new-phone flow: the restore gate in `sessionRedirect` (`SessionGate.restoring` while `SyncService.isRestored` is false: the session's account has not completed its first pull here) and Przywracanie (`/restore`): progress, a Polish failure with "Spróbuj ponownie", a retry on return to the app, "Wyloguj", no skip; `SyncService.init()` reads the restored account before `runApp`. No Maestro flow (e2e has no backend, so no gate). Not yet: a run against the real RPCs; the first pull is one unpaged call with a 60 s timeout (2026-12-03).
- [ ] `purge-deleted` nightly cron (30 days) + `tombstones`; `sync_push` rejects tombstoned ids; phone-side purge.
- [ ] `export-account` and `delete-account` functions (cancel reminders, hard delete, `account_deletions`, auth user removal); `account_deletions` table; plus a service-role path to run it for an e-mail request (`/usun-konto/` promises it within a month).
- [ ] Self-hosting notes (Docker compose on Hetzner) in `supabase/README.md`.

## M6 – SMS reminders

- [ ] **Decide before the first server-rendered message:** how the SMS and e-mail renderers name a default trade or service type. Since 2026-10-06 a default row stores only the enum in `template_key` and a null `name`; the app localizes it from `app_pl.arb`, but the server (`{usluga}`, the client portal, any mail naming a service) has no l10n. Options: (a) a server-side copy of the template names per language in `functions/_shared/`, kept in step with the ARB by a CI check; (b) the app writes the localized name into `name` when it copies a default (simple, but a later language change does not rename copied rows); (c) the app pushes a rendered name into a separate column or the reminder row itself. Record the choice in `BACKEND_SCHEMA.md` ("service_types") and `TRD.md`.
- [ ] `send-due-reminders` (daily) and `send-pending-sms` (every 5 min) edge functions.
- [ ] `SmsGateway` adapter selected by `SMS_PROVIDER` (smsapi | serwersms | console): SMSAPI implementation, console stub, shared contract test; start on SMSAPI pay-as-you-go.
- [ ] Template editor with placeholders and live preview; offsets in settings.
- [ ] Delivery-report webhook; statuses visible in client history.

## M7 – Settings, onboarding and integrations

- [ ] Profile, sender name, template, offsets, SMS balance.
- [ ] Planner settings: working hours, slots per day, slot length, home location, travel speed, route mode.
- [ ] Settings → "Eksportuj dane" and "Usuń konto" (export first, re-auth, confirmation word, local wipe); "export this client" on the client screen.
- [ ] First-run onboarding: profile → pick trades (seeds service types, replacing the `CatalogService.ensureDefaults` call in `ClientFormCubit`) → import contacts → promo code → notification permission → on Android, the call-screening role and contacts for the caller card.
- [x] Trades and service types editor (rename, cycle, price, archive, add; add a custom trade; restore defaults). Więcej (`/more`, the last tab, one row for now) → Usługi i cykle (`/more/services`, inside the tab; its sheets cover the bar) lists the trades as groups. The service-type sheet renames (a blank name brings a default's localized name back), changes the cycle (1 to 120 months, `ServiceType.maxCycleMonths`; the equipment's due dates move in the same transaction), sets the default price (`parseMoney` → grosze) and archives (`is_archived`: hidden from pickers, kept on cards, in the history and on the due list; not `deleted_at`, which would drop the name everywhere). "Dodaj usługę" under each trade, "Dodaj branżę" and "Przywróć domyślne" (`copyDefaults(TradeTemplate.values)`: copies the missing templates and restores soft-deleted ones, keeps the user's values, so an archived type stays archived). `CatalogService.saveServiceType` replaces `setCycle`; the editor does not seed the catalogue. Not yet: renaming or archiving a trade, prefilling the visit price from the default (2026-11-12).
- [ ] Android caller card (moved from V1 on 2026-11-24): a call from a number in the book shows the client's card (`APP_FLOW.md`, "Połączenie przychodzące"). `CallScreeningService` stays Kotlin, since the OS instantiates it; it screens calls from contacts only while the app holds `READ_CONTACTS`, must call `respondToCall` within 5 s, and shows the card by launching an activity rather than an overlay. Onboarding asks for the call-screening role and contacts. Play's permissions declaration and the privacy policy URL (M9) are needed before review.
- [ ] Vendor adapters in `apps/mobile/lib/app/integrations/`: `SentryReportingService` (EU DSN), `PosthogAnalyticsService` (EU host), `FcmPushNotificationsService`; chosen from `AppConfig` in `_registerReporting()`.
- [ ] Analytics events as constants in the services that emit them; no strings in cubits.

## M8 – Waitlist site and mailing

Moved ahead of M1 on 2026-09-29: the waitlist goes live first, to measure
interest before the app is built.

- [x] `waitlist_signups` + `rate_limits` migration with service-role-only SQL functions and pgTAP tests; `waitlist-signup` edge function (origin check, decoy field, per-caller and overall rate limits, 15-minute mail throttle) (2026-09-29).
- [x] `EmailGateway` adapter (`functions/_shared/email/`) selected by `EMAIL_PROVIDER` (brevo | console): Brevo implementation, console stub, shared contract test (2026-09-29).
- [x] `waitlist-confirm`, `waitlist-unsubscribe` (page button + `List-Unsubscribe` one-click; GET never acts) (2026-09-29).
- [x] Waitlist and product website are one Jaspr site, `apps/website`; `apps/waitlist` removed (2026-09-29).
- [x] Waitlist home page in `apps/website` from the claude.ai/design mock-up: hero, how it works, audience, comparison, seven-question survey + contact step (`@client` `SignupForm`) → `waitlist-signup`, promo code on screen, sticky call to action on phones; self-hosted IBM Plex (2026-09-29).
- [x] `waitlist-signup` takes the survey `answers`, an optional `phone` (E.164) and `consent`; expand-only migration `*_waitlist_survey.sql` with pgTAP tests (2026-09-29).
- [x] `/potwierdz/` and `/wypisz/` pages (`noindex`), one `@client` button each that posts the `#t=` token to `waitlist-confirm` / `waitlist-unsubscribe`; `/prywatnosc/` notice (GDPR art. 13) (2026-09-30).
- [x] Controller and contact on the site: USŁUGI IT Ryszard Schossler, NIP and `r.schossler@rsapps.org` in `apps/website/lib/constants/site.dart` (2026-09-30).
- [x] Before the site goes live: a legal read of `/prywatnosc/` (Supabase's transfer wording in particular).
- [x] Waitlist retention job, because `/wypisz/` and `/prywatnosc/` promise it: `waitlist_purge()` daily from `pg_cron` deletes a row 30 days after `unsubscribed_at`, keeping only an HMAC of the address in `waitlist_opt_outs`, which `waitlist_signup` checks so the opt-out holds; it also drops day-old `rate_limits` windows (`*_waitlist_retention.sql`, pgTAP) (2026-10-19).
- [x] `promo_reward` defaults to `trial_90d`, earlier rows backfilled (`*_waitlist_promo_reward.sql`, pgTAP): the page promises "3 miesiące za darmo" (2026-09-30).
- [x] Both mails name the reward ("3 miesiące za darmo"), as the page does (2026-09-30).
- [x] Brevo sending domain `rewizyta.rsapps.org` authenticated (Brevo code, DKIM, DMARC `p=none`, branded link subdomain `em.rewizyta`; all DNS-only in Cloudflare) (2026-09-30).
- [x] Brevo: sender `lista@rewizyta.rsapps.org`, replies to `r.schossler@rsapps.org` through `WAITLIST_REPLY_TO` (no Cloudflare Email Routing: it takes over the root MX and would break `rsapps.org` mail); API key with IP blocking off (Supabase has no fixed IPs; off on 2026-09-30, but Brevo can switch it on after a 30-day learning phase, so look at Security → Authorized IPs after the first sends and again a month later; a blocked send shows as "brevo: 401" in the `waitlist-signup` log and as "E-mail … nie wyszedł" on the page); ask Brevo support to switch off tracking (open pixel, link rewriting), disclosed on `/prywatnosc/` until then. Then a real send on staging: the confirm and unsubscribe links must survive Brevo's link redirect with the `#t=` fragment intact; Gmail, Outlook, WP, Onet, Interia; whose `List-Unsubscribe` reaches the inbox (if Brevo's, mirror its unsubscribes through a webhook); any Brevo footer.
- [x] Hosting on Cloudflare Workers static assets (`apps/website/wrangler.jsonc`): 404 page, `web/_headers` (CSP, HSTS, font cache), `robots.txt` and a sitemap; `deploy-website.yml` deploys staging on merge and production on a `v*` tag, like the backend. Checked locally with `wrangler dev` (2026-09-30).
- [x] Cloudflare setup: an "Edit Cloudflare Workers" API token (account + `rsapps.org` zone) and the account id as `CLOUDFLARE_API_TOKEN` / `CLOUDFLARE_ACCOUNT_ID` on both GitHub environments; no existing DNS records on `rewizyta` and `staging.rewizyta` (the first deploy creates them); Rocket Loader and Web Analytics off.
- [x] Production backend for the waitlist: Pro, or free plus the keepalive job (a paused project breaks the form; check what backups the free plan keeps, and dump the list yourself if none); function secrets `EMAIL_PROVIDER=brevo`, `BREVO_API_KEY`, `WAITLIST_SITE_URL` (`https://rewizyta.rsapps.org`; staging: `https://staging.rewizyta.rsapps.org`), `WAITLIST_FROM_EMAIL`, `WAITLIST_REPLY_TO`, `WAITLIST_IP_SALT` on each project; the first `v*` tag deploys migrations and functions.
- [x] Site icon: the header mark as `web/favicon.svg`, `favicon.ico` (16/32/48) and `apple-touch-icon.png`, linked from the document head (2026-09-30).
- [x] Sharing: Open Graph tags and a 1200×630 image (`web/og-image.png`, rendered from `og/og-image.html`); `SITE_URL` set per target by `deploy-website.yml` (2026-10-22).
- [x] Data processing agreements accepted with Supabase, Brevo and Cloudflare (the notice says they exist; Cloudflare is named on `/prywatnosc/` since 2026-09-30).

Not needed to go public, only for the app launch:

- [ ] Supabase Auth custom SMTP pointed at the same Brevo account.
- [ ] Launch-mail function with batching and `last_mailed_at`; `scaleway` adapter when volume outgrows Brevo's free plan.
- [ ] Once the launch date is set: `waitlist_purge()` deletes every remaining row 12 months after it, hashing the unsubscribed ones, as `/prywatnosc/` promises.
- [ ] `redeem-promo` function and the onboarding step that calls it.

## M9 – Product website

The app's information and support site that the store listings link to, not a
web version of the app (see `TRD.md`, "Websites").

- [ ] Home at launch: replace the waitlist hero with what the app does, pricing and store badges; keep `/potwierdz/`, `/wypisz/`, `/prywatnosc/`. PL + EN.
- [x] Support page: FAQ and contact address (App Store "Support URL"). `/pomoc/`, Polish, pre-launch wording, on the shared `TextPage` frame; the footer links to it (2026-11-12).
- [ ] Privacy policy (both stores' "Privacy Policy URL") and terms with the DPA (umowa powierzenia), the sub-processor list (Supabase EU, SMSAPI/SerwerSMS, Scaleway, Sentry EU, PostHog EU, FCM) and the retention table from `BACKEND_SCHEMA.md`. Say that client addresses (the address only) go to the phone's platform geocoder, Google on Android and Apple on iOS, to place them on the day's route.
- [x] Account deletion page: the in-app path and an e-mail request route that works without reinstalling (Play Data safety "Delete account URL"). `/usun-konto/`, Polish, pre-launch wording, on the shared `TextPage` frame (2026-11-12).
- [ ] At launch: rewrite `/pomoc/` and `/usun-konto/` for the shipped app (drop the pre-launch lines and waitlist questions, check the Settings path and sign-in wording against M5/M7, name the SMS gateway and its log retention), add the `/usun-konto/` footer link and the EN versions.

## M10 – Security audit

Last before launch, after M5–M7 (moved into the MVP on 2026-12-02): real
client data reaches the server for the first time at launch.

- [ ] Audit the whole system and fix what it finds before the first public release: RLS and grants on every table and function (pgTAP proves a user reaches no other user's rows, through `sync_push`/`sync_pull` and every `security definer` function included); the edge functions (auth, origin and input checks, rate limits, secrets); encryption and keys (Vault, the SQLCipher keystore key); the app (no secrets in the bundle, logs and crash reports free of personal data, exported Android components, the caller card's permissions, deep links); dependencies; and the export and deletion paths. Findings not yet fixed are tracked privately, never in a public issue (`SECURITY.md`).

## V1 (after MVP ships)

- [ ] Monthly summary and export.
- [ ] "Przypomnienia" passes and SMS top-ups: Play one-time products (`pass_12m`, `pass_1m`, `sms_200`) with `in_app_purchase`, `verify-purchase` function (Play Developer API, `purchases` table, `paid_until` / `sms_balance`), 300 SMS/month fair-use check in `send-pending-sms`, expiry push + e-mail, `BILLING_ENABLED` off for self-hosters. See `docs/PRD.md`, "Pricing" and `docs/TRD.md`, "Billing".
- [ ] Push notifications from the server ("3 clients due this week", low balance) through `devices`; `PushSender` adapter with `PUSH_PROVIDER` (fcm | ntfy | console).
- [ ] `reminders` 12-month purge.

## Client portal (after MVP)

Decided 2026-10-01; see `PRD.md`, "Client portal" for what and why and
`TRD.md`, "Client portal" for the design. Needs M5 (the server holds
the clients), M9 (the site) and, for the invitation link, M6. Two stages; the
second only if the first is used.

### Stage 1 – see my technicians

- [ ] Expand-only migration: `clients.email` (nullable, lower-cased by a check, indexed), `profiles.portal_enabled` (default true), `client_links` with the standard technician policy, `portal_claim_links()`, `portal_claim_invite(token)` and `portal_overview()` as `security definer` functions for `authenticated`, the trigger that revokes `email` links when a card's e-mail changes; pgTAP: a portal user sees only linked, non-deleted cards of technicians with the portal on, never prices, notes or addresses, and nothing of a technician who switched it off.
- [ ] Drift: `clients.email`, read-only `client_links` pulled like `reminders` and never pushed; `schemaVersion` bump.
- [ ] App: e-mail field on the client form ("E-mail – portal klienta"), a "Portal" badge on a linked card, the switch in Settings, the `{portal}` placeholder in the template editor; the daily job mints or refreshes the invite token when it renders a message containing it.
- [ ] Supabase Auth for the portal: e-mail OTP as a six-digit code (`{{ .Token }}` in the magic-link template; a link would break in the mail app's browser), custom SMTP through Brevo shared with the app's auth and the waitlist (watch the free plan's daily cap), `otp_expiry` and the send rate limit in `config.toml`.
- [ ] Site: `/klient/` and `/k/` (`noindex`) with a `@client` sign-in and overview component; the publishable key and project URL at build time like `FUNCTIONS_URL`; a small GoTrue + PostgREST client next to `waitlist_client.dart` (or the pure-Dart `supabase` package if it builds under Jaspr's analyzer pin); session in `localStorage`, sign-out; "your technician is not on Rewizyta?" link to send.
- [ ] Privacy notice and terms: a section for the portal account (we are the controller), the DPA line that the portal shows a card on the technician's instruction, the reassigned-number caveat; portal account deletion from the page (`auth.admin.deleteUser` and the links).
- [ ] Analytics: sign-ins and linked cards per technician, to decide whether stage 2 is worth building.

### Stage 2 – an account

- [ ] Account: name, password or passkey, phone verified by SMS code (Supabase send-SMS hook through the `SmsGateway` adapter, so a self-hoster's gateway works) and phone-based linking; decide the default of `portal_enabled` for existing technicians before this ships.
- [ ] `portal_requests` (ask for a date, confirm or cancel an appointment, correct the contact details), pulled by the app; accept or decline with one tap, a push when one arrives.
- [ ] Service-history download for the client.
- [ ] If this is used, drop two-way SMS from Later.

## Later

- [ ] PDF service report with signature.
- [ ] Multiple technicians.
- [ ] Two-way SMS (one platform receiving number; costs the alphanumeric sender). Blocked on multi-technician accounts.
- [ ] Phone-side reminder rendering as an opt-in E2EE mode for self-hosters (server holds only ciphertext).
