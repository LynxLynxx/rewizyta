---
title: "feat(app): geocode client addresses and show the km on Dziś"
type: feat
date: 2026-12-02
---

## feat(app): geocode client addresses and show the km on Dziś - Standard

## Overview

M4 item "Geocode the client's address on save (platform geocoder) so the
planner has coordinates, and show the km on Dziś" (`docs/IMPLEMENTATION_PLAN.md`,
M4, first open item). Two halves, one PR:

- **Geocoding.** A client's address gets `lat`/`lng` from the phone's own
  geocoder (Android `Geocoder`, iOS `CLGeocoder`) through the `geocoding`
  package, behind a `GeocodingService` adapter. Nothing waits on it.
- **Km on Dziś.** The subtitle's "ok. {km} km", a planned row's "{km} km",
  the week cards' "· {km} km" and "Ułóż trasę najkrócej · {x} km mniej".

## Problem Statement / Motivation

No client has coordinates today: `ClientsServiceImpl.saveClient` keeps or
clears `lat`/`lng` but nothing ever sets them. So `DayPlan.optimised()` treats
every stop as infinitely far and "Ułóż trasę najkrócej" only sorts by hour,
`fitsWorkingHours` ignores travel, and Dziś shows no distances. The Today plan
(`docs/plan/2026-11-24-feat-today-screen-plan.md`, "Decisions recorded")
deferred every km figure to this item.

## Proposed Solution

### 1. The adapter (rewizyta_services + app/integrations)

Follow the contacts slice (`contacts_service.dart`, `noop_contacts_service.dart`,
`app/integrations/flutter_contacts_service.dart` and its test).

```dart
// packages/rewizyta_services/lib/src/geocoding/geocoding_service.dart
/// Address → coordinates through the phone's own geocoder (Google's on
/// Android, Apple's on iOS); no paid API and no account.
abstract interface class GeocodingService() {
  /// The first match for [address], or null when nothing matches. Throws
  /// [GeocoderUnavailableException] when the geocoder can't answer: offline,
  /// none on the device, or no answer within the timeout.
  Future<LatLng?> locate(String address);
}

// noop_geocoding_service.dart: locate → null.
```

- `GeocoderUnavailableException` is typed, in `rewizyta_models`
  (`src/client/client_exceptions.dart`, next to the other client errors;
  exported through the barrel). No l10n: no screen shows it.
- `apps/mobile/lib/app/integrations/platform_geocoding_service.dart`:
  `PlatformGeocodingService implements GeocodingService` over the `geocoding`
  package (latest is 5.0.1; the pub cache only has 3.0.0, so **read the
  resolved version's source** for the call, its locale handling and what it
  throws, don't recall it). Mapping:
  - a result → its first location as `(lat:, lng:)`;
  - "no result" (the package's no-result exception, or an empty list) → null;
  - any other exception (a `PlatformException`, `MissingPluginException`, a
    `TimeoutException` from a 10 s `.timeout`) → `GeocoderUnavailableException`.
  - If the package takes a locale, use Polish (`pl_PL`).
  - Keep the mapping testable without a device, the way
    `flutter_contacts_service_test.dart` tests `pickedContactFrom`: either a
    `@visibleForTesting` pure function, or a fake of the package's platform
    interface (`GeocodingPlatform.instance = …`) if the resolved version has
    one. Test: a location, no result, a platform error, a timeout.
- `flutter pub add geocoding` in `apps/mobile` (only the app depends on it).
- `apps/mobile/android/app/src/main/AndroidManifest.xml` gets
  `<uses-permission android:name="android.permission.INTERNET"/>`: only the
  debug and profile manifests have it, so a release build could not look an
  address up (and Supabase needs it in M5 anyway). No location permission:
  forward geocoding needs none.
- DI: `registerLazySingleton<GeocodingService>(PlatformGeocodingService.new)` in
  `_registerReporting()` (tier 6, the adapters; extend its doc comment), and
  `ClientsServiceImpl` takes `get<GeocodingService>()`.

### 2. `ClientsService.locateClients()`

```dart
/// Looks up and saves the coordinates of live clients that have an address
/// and none yet. Never awaited by the UI: the client form calls it after a
/// save, Dziś when it opens and on resume. Never throws an [Exception].
Future<void> locateClients();
```

`ClientsServiceImpl` gets a `GeocodingService _geocoding` constructor
parameter (after `_transaction`). Behaviour, exactly:

- **Candidates:** `_repository.watchAll().first`, clients with `lat == null ||
  lng == null` and a non-null query.
- **Query:** `[addressLine, '$postalCode $town' trimmed]`, empty parts
  dropped, joined with `', '`, e.g. `ul. Polna 3, 37-100 Łańcut` or
  `Wola Mała 12, Łańcut`. Review: the planned `, Polska` suffix is gone. On
  an Android emulator a nonsense address with it came back as Poland's
  centroid (51.92, 19.15), inside the bounding box; without it, null. Real
  addresses resolved the same either way. Null when `addressLine`, `postalCode` and
  `town` are all null. **Never the name, phone or note**: the address is all
  that leaves the phone.
- **One run at a time:** `_running ??= _run().whenComplete(() => _running = null)`;
  a call during a run returns that run (iOS's `CLGeocoder` refuses overlapping
  lookups, and two triggers rarely need two runs).
- **A run loops** until no candidate is left: read candidates, geocode each in
  turn, then read again. A client saved during the run is picked up by the
  next pass. It terminates because every attempt either writes coordinates,
  lands in the session skip set, or is marked tried for the run.
- **Not found (null) or outside Poland** (lat 49.0–54.9, lng 14.1–24.2; a
  same-named place abroad would wreck the route order silently, so null beats
  a doubtful match) → add `'${client.id}|$query'` to a session-long
  `_notFound` set and skip it in later passes and runs. A new address is a new
  key, and an app restart clears the set. No new column.
- **`GeocoderUnavailableException`** → that client is skipped for the run and
  the next trigger retries it (offline in a basement, back online on resume).
  Review: it no longer ends the run, because iOS reports a plain no-match as
  the same error, and one bad address would hold up every client after it.
- **Guarded write:** re-read with `_repository.find(id)`; write only if it is
  still live, still lacks coordinates, and its query is unchanged. Write
  `client.copyWith(lat: Optional(lat), lng: Optional(lng), updatedAt: _now())`
  through `_repository.upsert` (it syncs like any edit; last-write-wins needs
  the bumped `updated_at`).
- **Outside any transaction.** `locateClients` is never called from
  `saveClient` / `saveClientWithEquipment`: a future started inside
  `TransactionRunner.run` inherits drift's transaction zone and could write
  through a closed transaction. The callers are cubits, after the save returns.
- **Errors:** any other `Exception` (a database failure) ends the run quietly;
  an `Error` is a bug and propagates.

### 3. Triggers (rewizyta_blocs)

- `ClientFormCubit.save`: after a successful `saveClientWithEquipment`,
  `unawaited(_clientsService.locateClients())`. Not on a validation or save
  error.
- `TodayCubit.init`: `unawaited(_clientsService.locateClients())`.
- `TodayCubit.refreshDay` (the page calls it on every resume): the same call,
  **before** the same-day early return. Update its doc comment.
- Existing tests that mock `ClientsService` for these cubits must stub
  `locateClients()` (`thenAnswer((_) async {})`), or mocktail returns null for
  a `Future<void>`.

### 4. `DayPlan.routeKm` (rewizyta_models)

`totalKm` stays as it is (`travelMinutes` and `fitsWorkingHours` use it). Add:

```dart
/// [totalKm] when it is the whole route: every stop located and at least one
/// leg (two stops, or one stop and a home). Null otherwise, never 0 for
/// unknown.
double? get routeKm =>
    stops.isNotEmpty &&
        stops.every((stop) => stop.location != null) &&
        (stops.length > 1 || settings.home != null)
    ? totalKm
    : null;
```

`home` is null until M7, so today: the first stop has no leg, a one-stop day
has no km, and the total is the legs between stops (no way out or home).

### 5. Km on Dziś (rewizyta_view_models, rewizyta_localization, app)

- `formatKm(double km)` in `rewizyta_view_models/lib/src/formatters/`
  (`km_formatter.dart`, exported): one decimal, comma: `18.46` → `18,5`,
  `3` → `3,0`. No unit: the l10n string carries "km".
- `TodayStopViewModel` gains `final double? legKm` (from `plan.legKm(index)`,
  passed into `fromDomain`) and `String? legLabel(AppLocalizations l10n)` →
  `3,2 km` or null. In `props`.
- `TodayDayViewModel` gains `final double? routeKm` (`plan.routeKm`) and
  `final double? savingKm`: `plan.routeKm - plan.optimised().routeKm` when
  both are known and the difference is at least 0.05 (so it never shows
  "0,0 km mniej"); null otherwise. Both in `props`. Then:
  - `subtitle(l10n)`: `25.11 · 4 wizyty · ok. 18,5 km · 1 zrobione`; the km
    part only when `routeKm` is known.
  - `optimiseLabel(l10n)`: `Ułóż trasę najkrócej · 2,3 km mniej`, or the
    plain `todayOptimise` without a saving. The button's visibility still
    follows `canOptimise` and nothing else.
  - `weekSummary(l10n)`: `wolne` on an empty day; else `{n} wiz.` plus
    ` · {km} km` when `routeKm` is known. The week card uses it instead of its
    inline ternary.
- New ARB keys in `app_pl.arb`, each with an `@` description and a `String`
  placeholder `km`: `todayRouteKm` "ok. {km} km", `todayKm` "{km} km",
  `todayOptimiseSaving` "Ułóż trasę najkrócej · {km} km mniej".
- `today_page.dart`:
  - a **planned** row shows `legLabel` (muted `labelMedium`) where the done
    and no-show rows show their tag, with the same large-text stacking rule;
    done rows keep "zrobione", no-show rows "nie było";
  - the optimise button reads `optimiseLabel`;
  - the week card's trailing text is `weekSummary`;
  - the next-stop card shows no km (not in the design).

### 6. Docs

- `docs/IMPLEMENTATION_PLAN.md`: tick the M4 geocoding item with a dated note
  (2026-12-02) in the style of the others: what triggers it, the query, the
  skip/retry rule, which km figures show and that the first leg waits for a
  home (M7). In M9's privacy-policy item, add that the platform geocoder
  (Google on Android, Apple on iOS) receives client addresses.
- `docs/APP_FLOW.md` status paragraph (around line 29): Dziś shows km once
  clients are located; still no Dojazd.
- `docs/TRD.md`:
  - "Day planning": a geocoding bullet (when it runs, the query, Poland-only
    results, the skip/retry rule, that only the address goes to the OS
    geocoder, Google's on Android and Apple's on iOS, never the name);
  - the third-party adapters table: a `GeocodingService` row (platform
    geocoder, no-op, `…/platform_geocoding_service.dart`);
  - the app stack list (around line 89): add `geocoding`.
  - TRD already chose the platform geocoder ("Open source and
    self-hosting"); record it, don't reopen it.
- `CLAUDE.md`: add `GeocodingService` to the adapter list in "Third-party
  SDKs sit behind adapters" and to the `rewizyta_services` repo-map row.

## Implementation Phases

### Phase 1: Models

- **Status:** Done
- **Scope:** `DayPlan.routeKm`, `GeocoderUnavailableException`.
- **Files:** `day_plan.dart`, `client_exceptions.dart`, `day_plan_test.dart`.
- **Acceptance:** `routeKm` is null with an unlocated stop, null for one stop
  without a home, the sum of the inter-stop legs for 2+ located stops without
  a home, and includes the legs from and to home when one is set.
- **Validation:** `cd packages/rewizyta_models && dart test`

### Phase 2: Adapter and service

- **Status:** Done (geocoding 5.0.1 resolved. Its non-legacy API has no
  no-result exception: no match is an empty list, so that is the only null
  path. The locale is `Locale('pl')`, not `pl_PL`: Android parses it with
  `Locale.forLanguageTag`. The mapping is the `@visibleForTesting`
  `locationFrom`; a missing platform implementation also maps to unavailable.
  A run tries each client and address once, so a write the guard refuses
  can't loop it. The tests use an in-memory repository, since a run re-reads
  until nothing is left. Review fixes: an unavailable geocoder skips the
  client instead of ending the run (iOS no-match), and the guarded re-read
  and write share one `TransactionRunner.run`.)
- **Scope:** sections 1 and 2.
- **Files:** `geocoding_service.dart`, `noop_geocoding_service.dart`, the
  services barrel, `clients_service.dart`, `clients_service_impl.dart`,
  `clients_service_impl_test.dart`, `platform_geocoding_service.dart` and its
  test, `dependencies.dart`, `apps/mobile/pubspec.yaml`, the main
  `AndroidManifest.xml`.
- **Acceptance (service tests, mocktail fakes, synthetic addresses only):**
  - a client with an address and no coordinates gets `lat`, `lng` and a new
    `updatedAt`; the geocoder got `ul. Polna 3, 37-100 Łańcut`;
  - clients with coordinates, without any address part, or deleted are not
    looked up;
  - null → no write, and a second `locateClients()` does not ask again for
    the same address; after the address changes it asks again;
  - a result outside Poland → no write, skipped like not found;
  - `GeocoderUnavailableException` on one client → the run goes on with the
    others; the next call tries that client again;
  - the address changes while the lookup is pending → no write;
  - two overlapping calls → one run (the geocoder is asked once per client);
  - a client saved during a run is located by the same run;
  - a repository `Exception` → `locateClients()` completes normally.
- **Validation:** `cd packages/rewizyta_services && dart test && cd ../../apps/mobile && flutter test test/app/integrations/`

### Phase 3: Triggers

- **Status:** Done (`ClientFormCubit.save` starts the lookup before its
  `isClosed` check, so a form closed during the save still locates.)
- **Scope:** section 3.
- **Files:** `client_form_cubit.dart`, `today_cubit.dart`, their tests.
- **Acceptance:** `save` calls `locateClients` once after success and never
  on a validation or save error; `init` calls it; `refreshDay` calls it on the
  same day and after midnight.
- **Validation:** `cd packages/rewizyta_blocs && flutter test`

### Phase 4: Km on Dziś

- **Status:** Done (the Tydzień header's summary is `Flexible` and wraps at
  200% text; with the km it overflowed.)
- **Scope:** section 5.
- **Files:** `km_formatter.dart`, the view-models barrel,
  `today_day_view_model.dart`, `today_stop_view_model.dart`, their tests,
  `app_pl.arb`, `today_page.dart`, `today_page_test.dart`.
- **Acceptance:**
  - view-model tests: `formatKm`; `legKm` per stop (null for the first stop
    without home); the subtitle with and without km; `savingKm` null below
    0.05 and when either total is unknown; `optimiseLabel` both ways;
    `weekSummary` free, without km and with km;
  - widget tests: a planned row shows `3,2 km`, a done row shows "zrobione"
    and no km; the subtitle shows `ok. … km`; the button reads `… km mniej`
    when there is a saving; a week card shows `2 wiz. · 7,4 km`; no overflow
    at `TextScaler.linear(2)` with km on the rows.
- **Validation:** `melos run l10n && cd packages/rewizyta_view_models && flutter test && cd ../../apps/mobile && flutter test test/pages/today/`

### Phase 5: Docs and full check

- **Status:** Done (`CLAUDE.md` updated in review). A local `melos run
  secrets` fails on files outside the change, because `gitleaks dir .` also
  reads git-ignored ones: the local `.env.staging`,
  `supabase/functions/.env.production`, and copies of
  `tool/check_secrets.sh` under `.claude/worktrees/`. The staged scan
  (`tool/check_secrets.sh --staged`, the pre-commit hook) and CI's clean
  checkout are what apply to the change.
- **Scope:** section 6, then the verification command.

## Success Criteria

```success-criteria
GOAL: Clients get coordinates from the platform geocoder without the UI waiting on it, and Dziś shows the route km, each planned stop's leg km, the week cards' km and the optimise saving whenever every stop of the day is located.

SUCCESS CRITERIA:
- DayPlan.routeKm is null for an unlocated stop or a lone stop without a home, else equals totalKm | verify: cd packages/rewizyta_models && dart test
- GeocodingService (+ no-op) sits in rewizyta_services; the geocoding package is imported only under apps/mobile/lib/app/integrations/ | verify: test -z "$(grep -rl "package:geocoding/" apps/mobile/lib packages | grep -v apps/mobile/lib/app/integrations/)"
- ClientsService.locateClients behaves as section 2 says (query, skip set, Poland check, unavailable skips the client for the run, guarded write in one transaction, one run at a time, re-read passes, never throws an Exception) | verify: cd packages/rewizyta_services && dart test test/clients_service_impl_test.dart
- PlatformGeocodingService maps a location, no result, a platform error and a timeout | verify: cd apps/mobile && flutter test test/app/integrations/
- ClientFormCubit.save and TodayCubit.init/refreshDay trigger locateClients without awaiting it | verify: cd packages/rewizyta_blocs && flutter test test/client_form_cubit_test.dart test/today_cubit_test.dart
- Dziś shows "ok. {km} km", a planned row's "{km} km", "· {km} km" on week cards and "· {x} km mniej" on the button, only when known | verify: cd packages/rewizyta_view_models && flutter test && cd ../../apps/mobile && flutter test test/pages/today/today_page_test.dart
- The release manifest has INTERNET | verify: grep -q "android.permission.INTERNET" apps/mobile/android/app/src/main/AndroidManifest.xml
- The Android app still builds with the new plugin | verify: cd apps/mobile && flutter build apk --debug
- Generated code is current, the workspace analyzes clean, keeps the layering, passes every test and the secrets scan | verify: melos run gen && melos run l10n && melos run analyze && melos run layering && melos run test && melos run secrets
- Docs match the code: the M4 geocoding item ticked with a dated note, APP_FLOW's status no longer says "no km figures", TRD names GeocodingService, CLAUDE.md lists it | verify: grep -q "\[x\] Geocode the client" docs/IMPLEMENTATION_PLAN.md && ! grep -q "no km figures" docs/APP_FLOW.md && grep -q "GeocodingService" docs/TRD.md && grep -q "GeocodingService" CLAUDE.md
- On a device, a new client with a real address gets coordinates, and a day with two located stops shows km on Dziś | verify: manual 1. Run the app on an Android phone or a Google APIs emulator online. 2. Add two clients with addresses in neighbouring towns and book both tomorrow. 3. Dziś → tomorrow shows "ok. … km" and the second row "… km".

NON-GOALS:
- Dojazd, opening a stop in maps, "~km, ~min" between stops (M4 "Open a stop in maps").
- Booking proposals (M4).
- A home location or any planner setting (M7); the first leg stays unknown until then.
- A "geocode failed" column, a manual pin, or a reverse-geocode check of the match.
- Km on the next-stop card.
- A Maestro flow: no new journey, and the emulator's geocoder makes km flaky; existing flows must not depend on km.

VERIFICATION COMMAND: melos run gen && melos run l10n && melos run analyze && melos run layering && melos run test && melos run secrets && (cd apps/mobile && flutter build apk --debug) && grep -q "android.permission.INTERNET" apps/mobile/android/app/src/main/AndroidManifest.xml && grep -q "\[x\] Geocode the client" docs/IMPLEMENTATION_PLAN.md && ! grep -q "no km figures" docs/APP_FLOW.md && grep -q "GeocodingService" docs/TRD.md && grep -q "GeocodingService" CLAUDE.md
```

## Dependencies & Risks

- **Depends only on merged work:** `DayPlan` / `DayPlanService` (#23), Dziś
  (#31), the contacts adapter as the pattern (#24).
- **Do not run `melos run check` or `melos bootstrap`'s site hook:** the site
  does not resolve on Dart 3.14 (`CLAUDE.md`). Use the app-only commands above.
- **Privacy:** the address goes to Google (Android) or Apple (iOS). TRD
  chose this; the privacy-policy item (M9) gains the line.
- **Emulators without Google Play** have no geocoder: `locate` throws
  unavailable and nothing changes, which is the intended degradation.
- **iOS** is not built here (Android first); `geocoding_darwin` needs no
  Info.plist key for forward geocoding.

## References

- Contacts adapter to copy: `packages/rewizyta_services/lib/src/contacts/`,
  `apps/mobile/lib/app/integrations/flutter_contacts_service.dart`,
  `apps/mobile/test/app/integrations/flutter_contacts_service_test.dart`
- Client save and the coordinates rule: `packages/rewizyta_services/lib/src/client/clients_service_impl.dart` (`saveClient`, `keepsCoordinates`)
- Planner: `packages/rewizyta_models/lib/src/planner/day_plan.dart`, `road_distance.dart`, `planner_settings.dart`
- Dziś: `packages/rewizyta_blocs/lib/src/today/today_cubit.dart`,
  `packages/rewizyta_view_models/lib/src/today/`, `apps/mobile/lib/pages/today/today_page.dart`
- DI: `apps/mobile/lib/app/dependency/dependencies.dart` (`_registerReporting`, `_registerServices`)
- Spec: `docs/APP_FLOW.md:81-82`, `docs/TRD.md` "Day planning" and "Open source and self-hosting", `docs/BACKEND_SCHEMA.md` (`clients.lat`, `lng`)
