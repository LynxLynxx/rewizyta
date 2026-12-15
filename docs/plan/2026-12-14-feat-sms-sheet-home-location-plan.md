---
title: "feat(app): SMS sheet on Klient and the home location in Ustawienia"
type: feat
date: 2026-12-14
---

## feat(app): SMS sheet on Klient and the home location in Ustawienia

## Overview

Step 1 of `docs/plan/2026-12-09-feat-remaining-ui-plan.md`: A5 (the SMS sheet)
and A1 (the home location). Decided on 2026-12-14:

- **A5 is a hand-off, never a send.** The sheet fills the Ustawienia template
  for the client, lets the technician edit it, counts characters and SMS, and
  hands the text to the phone's messaging app (`sms:` with a `body`). The app
  sends nothing itself, so hard rule 6 holds.
- **A1 is the home location only.** `route_mode` is dropped: nothing reads
  it, and Dziś already covers both modes (a drag writes the order, "Ułóż trasę
  najkrócej" runs nearest-neighbour). The planner already reads the home
  (`PlannerSettings.fromProfile` → `DayPlan`: the first leg, the order and the
  way back), so A1 is the editor.
- **No "Użyj lokalizacji".** It needs a location plugin, a location permission
  and a new adapter; the typed address covers it. Add it when someone asks.
- **The address is not stored.** `profiles` holds `home_lat`/`home_lng` only,
  so the typed address is geocoded once and dropped; the screen says whether a
  home is set and offers to clear it. No reverse geocoding, no new column.
- **Proposals for an empty day** (distance from home) stay out: `proposeDays`
  keeps skipping days without another client's stop.

## Placeholders on the phone

The server renderer (M6) does not exist yet; the sheet fills the template the
way the M6 job should:

| Placeholder | Value |
|---|---|
| `{imie}` | The client's name as stored (`clients.name`). |
| `{usluga}` | The localized name of the service type of the client's equipment due soonest. |
| `{termin}` | That equipment's next due date, `DD.MM.RRRR`. |
| `{firma}` | `profiles.business_name`. |
| `{telefon}` | `profiles.phone`, formatted. |

A placeholder without a value (no equipment, no due date, no profile yet)
stays in the text as `{usluga}`, so the technician sees what to fill in.

## Implementation Phases

### Phase 1: SMS sheet (A5)

**Status:** Done

**Scope:** `fillSmsTemplate` shared by `smsPreview` and a new
`ClientSmsViewModel`; `ClientDetailViewModel.sms`; `ClientDetailCubit` watches
the profile (never waiting on it); `SmsSheet` with `smsUri`; the card's SMS
button opens it.

**Files touched:** `packages/rewizyta_view_models/lib/src/settings/sms_preview.dart`,
`packages/rewizyta_view_models/lib/src/client/client_sms_view_model.dart`,
`packages/rewizyta_view_models/lib/src/client/client_detail_view_model.dart`,
`packages/rewizyta_blocs/lib/src/client_detail/client_detail_cubit.dart`,
`apps/mobile/lib/pages/sms/sms_sheet.dart`,
`apps/mobile/lib/pages/clients/widgets/client_card_header.dart`,
`apps/mobile/lib/app/dependency/dependencies.dart`, `app_pl.arb`, tests.

**Acceptance criteria:** the sheet opens prefilled with the client's values;
editing updates "{n} znaków · {m} SMS"; "Otwórz w Wiadomościach" hands
`sms:<phone>?body=<text>` (spaces as `%20`) to the system app and closes the
sheet; a blank text opens the bare thread (`sms:<phone>`), so the button
works without a template; the card opens without a profile.

**Validation:** view-model, cubit and page tests; `melos run analyze`,
`melos run layering`.

### Phase 2: Home location (A1)

**Status:** Done

**Scope:** `isInPoland` lifted into `rewizyta_models`; `Profile.copyWith`
takes the home; `ProfileService.locateHome(address)` (geocode, Poland check)
and `save(home:)`; `SettingsCubit` holds the home, the typed address, a
locating flag and the verdicts; a "Skąd wyruszasz" block in Plan dnia;
`GeocoderUnavailableException` gets a Polish message.

**Files touched:** `packages/rewizyta_models/lib/src/planner/road_distance.dart`,
`packages/rewizyta_models/lib/src/profile/profile.dart`,
`packages/rewizyta_models/lib/src/profile/profile_exceptions.dart`,
`packages/rewizyta_services/lib/src/profile/*`,
`packages/rewizyta_services/lib/src/client/clients_service_impl.dart`,
`packages/rewizyta_blocs/lib/src/settings/*`,
`packages/rewizyta_view_models/lib/src/exceptions/localized_exception.dart`,
`packages/rewizyta_view_models/lib/src/settings/profile_validation_error_x.dart`,
`apps/mobile/lib/pages/settings/widgets/settings_home_field.dart`,
`apps/mobile/lib/pages/settings/widgets/settings_home_address_field.dart`,
`apps/mobile/lib/pages/settings/widgets/settings_planner_section.dart`,
`apps/mobile/lib/app/dependency/dependencies.dart`, `app_pl.arb`, tests, docs.

**Acceptance criteria:** "Ustaw" geocodes the typed address and shows the home
as set; an address not found or abroad says so under the field; offline says
so in a snackbar; "Usuń" clears the home; "Zapisz ustawienia" writes the home
with the rest and keeps a loaded home untouched; a typed address that was
never set blocks the save with a message under the field.

**Validation:** model, service, cubit and page tests; `melos run analyze`,
`melos run layering`; `APP_FLOW.md`, `TRD.md` and the inventory plan updated.
