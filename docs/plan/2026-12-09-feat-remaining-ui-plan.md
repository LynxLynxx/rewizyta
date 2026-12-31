---
title: "feat(app): the UI that is still to build"
type: feat
date: 2026-12-09
---

## feat(app): the UI that is still to build

## Overview

The inventory of screens in `docs/APP_FLOW.md` against what exists in
`apps/mobile/lib/pages/`, with what each missing piece waits for and an order
to build it in. It is a planning document: each slice below gets its own plan
file when it starts. Where the claude.ai design and the docs disagree, the docs
win (`docs/DESIGN_BRIEF.md`, "Where the prototype and the docs disagree").

## Built (for reference)

Przywracanie, Logowanie (sign in, sign up, confirm, new password), Dziś (day and
week), Terminy, Klienci, Klient, Nowy klient / edycja, Zapisz wizytę, Umów
termin, Dojazd, Więcej, Usługi i cykle (with Usługa and Nowa branża), Podsumowanie
miesiąca, Konto (sign out only), Ustawienia (data, template, offsets, planner,
home location), the SMS sheet on Klient (A1 and A5, 2026-12-14:
`docs/plan/2026-12-14-feat-sms-sheet-home-location-plan.md`), the offline
banner and confirmations (C1 and C2, 2026-12-16:
`docs/plan/2026-12-16-feat-offline-banner-plan.md`).

## Still to build

### A. Finish screens that exist

| # | Piece | Where | Waits for | Size |
|---|---|---|---|---|
| A1 | ~~Ustawienia: home location and route mode~~ Done 2026-12-14: home only; route mode and "Użyj lokalizacji" dropped | `/more/settings`, "Plan dnia" | Geocoding adapter exists (`GeocodingService`); a field for the address, a "Użyj lokalizacji" action, and a `route_mode` switch. Nothing reads `route_mode` yet, so decide first whether it ships (YAGNI) or `DayPlanService` learns it | S–M |
| A2 | ~~Account: e-mail line and password change~~ Done 2026-12-31: a card with `signInEmail` and `ChangePasswordSheet` | `/more/account` | `AccountService.changePassword` existed. The hosted auth settings (secure password change) are set by hand, see `TRD.md` | M |
| A3 | ~~Export and account deletion~~ Done 2026-12-31, both on the Account screen | `/more/account` | App-side adapters for the `export-account` and `delete-account` functions (both exist server-side); needs the network (disabled offline with `errorOffline`: C3's widget, built here on `ConnectionCubit`); share sheet for the ZIP; re-auth, confirmation word, local wipe, then the sign-in screen. Journey 7 | L |
| A4 | ~~`clientExport` on Klient~~ Done 2026-12-31 | `/clients/:id` | A3's export adapter with `client_id` | S |
| A5 | ~~SMS sheet on Klient~~ Done 2026-12-14: prefills, the messaging app sends | sheet | Today the SMS button opens the system messaging app (`sms:`). The design's sheet is prefilled from the template, editable, with length and count. Reuses `smsPreview` and `SmsLength` from Ustawienia. Decide whether a phone-sent SMS belongs at all (hard rule 6 says the server sends reminders; this would only prefill the system app) | S |

### B. New screens

| # | Screen | Route | Waits for | Size |
|---|---|---|---|---|
| B1 | ~~Przypomnienia SMS~~ Done 2026-12-31 (#112, #113) | `/more/reminders` | M6: `send-due-reminders` and `send-pending-sms` functions, the `reminders` table pulled to the phone (it is read-only on the phone), the delivery-report webhook. UI: auto-send toggle (needs a `profiles` column or an `app_settings` flag, an expand-only migration), offsets (reuse Ustawienia's chips), template preview, "ZAPLANOWANE" queue, statuses. The usage bar and "Dokup SMS" are V1 (billing), so ship without them. The screen (#112: switch, status, preview) and the lists of planned and past reminders (#113) | L |
| B2 | ~~Reminder statuses in client history~~ Done 2026-12-31 | `/clients/:id` | B1 and the webhook | S |
| B3 | Pierwsze uruchomienie (onboarding) | `/onboarding` | Steps: profile and trades (this replaces `CatalogService.ensureDefaults` in `ClientFormCubit`), promo code (`redeem-promo`, M8), caller card (#128), where the clients come from, notification permission (FCM adapter, M7). Reuses `SettingsCubit` for the profile step and the catalogue restore for trades. Gate change: the router sends a first-run account here. The promo step is done (2026-12-31), and so is the caller card step (#128) | L |
| B4 | ~~Import z kontaktów~~ Done 2026-12-28 (from Klienci; onboarding calls it with B3) | sheet | `ContactsService` exists; a multi-select list over the phone's contacts, greyed "już w bazie" (match on E.164), "Dodaj {n} kontaktów" as one transaction. Called from onboarding and from Klienci | M |
| B5 | Incoming call (Android caller card) | system | Kotlin `CallScreeningService`, the call-screening role and `READ_CONTACTS`, an overlay card that reads the local database (the overlay is built, #126, and the client lookup by number is done, #189, the content, #127, and asking for the role on the first run, #128), Play's permissions declaration (M9) | L |
| B6 | Połączenie wychodzące | `/call/:clientId` | V1; the design shows a fake dialer. Not planned until a real use appears | – |

### C. Cross-cutting UI

| # | Piece | Waits for | Size |
|---|---|---|---|
| C1 | ~~Offline banner~~ Done 2026-12-16: in the shell, on every tab ("Bez zasięgu. Wszystko działa." + "{n} do wysłania") | `SyncStatusObserver` exists; a connectivity source (a small adapter). Sits under the status bar in the shell, never inside a builder that owns the Scaffold | M |
| C2 | ~~"gdy wróci zasięg" toast on offline actions~~ Done 2026-12-16: every confirmation of a write that syncs | C1's connectivity state, read where a write confirms | S |
| C3 | ~~"Wymaga internetu" on server-only actions~~ Done 2026-12-31: `NeedsInternet`, first used by the export | The state is there (`ConnectionCubit`, 2026-12-16); used by A2, A3, B3's promo code | S |
| C4 | First-run cards on Dziś and Terminy (the design's hints) | B3 finished, so they can point at it. The Klienci hint ("Import z kontaktów") returns with B4 | S |
| C5 | Boot skeleton | The gate's loading state, a placeholder in place of the blank frame | S |
| C6 | Push deep links (`/due`, `/more/reminders`) | FCM adapter and B1 | S |

## Order

1. ~~**A5 and A1, if kept**~~ Done 2026-12-14 – small, no backend. Decide A1's `route_mode` and A5's
   purpose first; either may be dropped.
2. ~~**C1, C2, C3** – the offline banner and its helpers.~~ Done 2026-12-16; C3's
   widget followed with the export (2026-12-31). Pure client work, and A2, A3 and B3 all depend on
   the "needs internet" state.
3. ~~**B4 Import z kontaktów**~~ Done 2026-12-28 – independent of the backend, and
   Klienci's empty state wants it.
4. ~~**A3 + A4 (export, delete)**~~ Done 2026-12-31 – the backend existed; this
   was the largest piece with no server dependency left. Also needed for store review.
5. ~~**A2 password change**~~ Done 2026-12-31.
6. **B3 onboarding + C4** – after B4 and A3's adapters, because its steps reuse
   them. Needs `redeem-promo` (M8) for the promo step; ship the step hidden until
   then.
7. **B1, B2, C6 (reminders)** – when M6's functions and the `reminders` pull are
   in. The longest chain, so the backend work should start in parallel with
   step 2.
8. **B5 caller card** – last: native code, a Play declaration, and the most
   review risk.
9. **C5** – whenever; cosmetic.

## Rules for every slice

- The hard rules and page pattern in `CLAUDE.md` apply: cubit injects services
  only, files within the size limits, no `context.watch`, no `_buildX()`, Polish
  strings through `app_pl.arb`, typed exceptions in `rewizyta_models`.
- Each slice ends with tests in every layer, a page test through
  `test/helpers/pump_app.dart`, `melos run analyze`, `melos run layering`, and
  the docs it changes (`APP_FLOW.md` row, `IMPLEMENTATION_PLAN.md` item).
- A journey from `APP_FLOW.md` gets a Maestro flow only where it can run from an
  empty database offline; screens that need a pulled profile (Ustawienia) are
  covered by page tests, and a flow needs a signed-in, seeded stack first
  (`bash tool/qa_start.sh --supabase`, after `supabase start` and
  `supabase db reset`, runs the app against the local seed from #70).
- Anything that only the design shows and no doc backs (SMS balance, "Dokup SMS",
  "Wyślij do księgowej", fake call screens) stays out until billing (V1).
