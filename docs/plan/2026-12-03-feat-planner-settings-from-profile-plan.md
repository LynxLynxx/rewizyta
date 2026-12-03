---
title: "feat(services): plan the day from the synced profile's settings"
type: feat
date: 2026-12-03
---

## feat(services): plan the day from the synced profile's settings - Standard

## Overview

The phone's half of M5's "Profile" line (`docs/IMPLEMENTATION_PLAN.md`): the
day planner reads `PlannerSettings` from the local `profiles` row that the
pull fills (#40), instead of the schema-default constant. Stacked on
`feat/m5-sync-service` (#40, on #37).

In scope:

- `PlannerSettings.fromProfile(Profile?)` in `rewizyta_models`: working hours
  parsed from the `time` text, `slots_per_day`, `slot_minutes`,
  `travel_speed_kmh`, `home_lat`/`home_lng` as `home`; the schema defaults
  when there is no row.
- `DayPlanServiceImpl` and `AppointmentsServiceImpl` take `ProfilesRepository`
  in place of their `settings` constructor parameter.
- `ProfilesRepository` registered in the DI container.
- Docs: `IMPLEMENTATION_PLAN.md` (M4 `DayPlanService` note, M5 "Profile"),
  `TRD.md` "Day planning".

Out of scope: `route_mode` (nothing reads it; TRD defers it to M7), the
settings editor (M7), onboarding, restore, `devices`, any SQL.

## Problem Statement / Motivation

M4 built the planner on `const PlannerSettings()`. #40 brings the account's
`profiles` row to the phone, but nothing reads it, so a technician who sets 4
slots of 120 minutes on another phone still gets 8 of 60 here, and a home
location never gives the first leg its km.

## Proposed Solution

### 1. Models (`rewizyta_models`)

`src/planner/planner_settings.dart`:

```dart
/// The planner's view of [profile]; the schema defaults without one (no
/// backend, or before the first pull).
factory fromProfile(Profile? profile) => profile == null
    ? const PlannerSettings()
    : PlannerSettings(
        home: switch ((profile.homeLat, profile.homeLng)) {
          (final lat?, final lng?) => (lat: lat, lng: lng),
          _ => null,
        },
        workStartMinutes: _minutes(profile.workStart) ?? const PlannerSettings().workStartMinutes,
        workEndMinutes: _minutes(profile.workEnd) ?? const PlannerSettings().workEndMinutes,
        slotsPerDay: profile.slotsPerDay,
        slotMinutes: profile.slotMinutes,
        travelSpeedKmh: profile.travelSpeedKmh,
      );

/// Minutes since midnight of a Postgres `time` as pulled (`08:00:00`, maybe
/// with a fraction): the hours and minutes, seconds ignored. Null for text
/// that is not `HH:MM…`, which a `time` column never sends.
int? _minutes(String time) { … }
```

The one place the `HH:MM:SS` text becomes minutes; `const PlannerSettings()`
stays the single source of the defaults.

Test (`test/planner_settings_test.dart`): `fromProfile(null)` and a profile
holding the schema defaults both equal `const PlannerSettings()`; a profile
with other values maps each field; `08:30:00`, `24:00:00`; garbage falls
back; one null coordinate gives no home.

### 2. Services (`rewizyta_services`)

- `pubspec.yaml`: `stream_transform: ^2.1.2` (already resolved through
  `bloc`).
- `DayPlanServiceImpl(AppointmentsRepository, ProfilesRepository,
  TransactionRunner, {now})`:
  - `Stream<PlannerSettings> _watchSettings() =>
    _profiles.watch().map(PlannerSettings.fromProfile)` (a method: each call
    a fresh stream).
  - `watchDay` / `watchDays`: the stops stream
    `.combineLatest(_watchSettings(), …)` (stream_transform, in place of a
    hand-written combine). Emits once both have arrived and again when either
    changes, so a pulled profile re-plans the open screen.
  - `_write` (`optimiseDay` / `reorder`) reads `await _watchSettings().first`
    before the transaction opens; `reorder` builds its plan with
    `plan.settings`.
- `AppointmentsServiceImpl(AppointmentsRepository, ProfilesRepository,
  TransactionRunner, {now, uuid})`: `book` reads the slot length the same way,
  after the past-time check and before the transaction.
- Both class comments lose "the schema defaults until `profiles` reaches the
  phone".

Tests: `MockProfilesRepository` and a `profile({…})` builder in
`test/helpers/mocks.dart`. Existing tests stub `watch()` with a profile that
maps to the settings they used before (home at 0,0; slot length 90), so their
assertions stay. New: `watchDay` re-emits with the new settings when the
profile changes (broadcast controllers); `optimiseDay` starts from the
profile's home and reads it outside the transaction
(`FakeTransactionRunner.isRunning`); `book` takes the profile's slot length,
the default without a profile, and reads it outside the transaction. A moved
booking keeps its stored length (unchanged behaviour, already tested).

### 3. Cubits (`rewizyta_blocs`)

No production change: `BookingCubit` and `TodayCubit` read `DayPlan.settings`.
One `BookingCubit` test, since its settings now change at runtime: a week
re-emitted with a longer slot offers fewer hours and drops a selected hour
that left the grid.

### 4. App (`apps/mobile`)

`dependencies.dart`: `registerLazySingleton<ProfilesRepository>(() =>
ProfilesRepositoryImpl(get<AppDatabase>()))` in `_registerRepositories`, and
the two services get `get<ProfilesRepository>()`.

### 5. Docs

- `IMPLEMENTATION_PLAN.md`: the M4 `DayPlanService` note (settings from the
  profile since M5, 2026-12-03); M5 "Profile": the phone reads it for the
  planner; ticked only if the server half is on the base branch (it is not:
  #39 builds it), so it stays open with the phone half described.
- `TRD.md` "Day planning": the settings come from the local profile, the
  defaults without one (a booking made before the first pull keeps the
  default length; a moved booking keeps its own); route mode still unread.

## Technical Considerations

- **Layering:** services import `rewizyta_repositories` already; models gain
  an import of `profile.dart` inside the same package. `melos run layering`.
- **Transactions:** the one-shot settings read happens before
  `TransactionRunner.run`, never a watch stream inside a transaction.

## Success Criteria

```success-criteria
GOAL: Dziś, the booking sheet and booking use the synced profile's planner settings, reactively, and the schema defaults without a profile.

SUCCESS CRITERIA:
- The time text is parsed in one place, with tests for null, defaults, values and garbage | verify: cd packages/rewizyta_models && dart test test/planner_settings_test.dart
- DayPlanService re-plans on a profile change and reads the profile's home for optimise; AppointmentsService.book takes the profile's slot length | verify: cd packages/rewizyta_services && dart test
- The booking sheet re-grids its hours when the week re-emits with other settings, and the existing cubit tests pass | verify: cd packages/rewizyta_blocs && flutter test
- The app's page tests pass | verify: cd apps/mobile && flutter test
- Analysis, format and layering are clean | verify: melos run analyze && melos run layering && melos run format
- No secrets or hosted identifiers | verify: melos run secrets
- The real container resolves DayPlanService and AppointmentsService with ProfilesRepository registered (no test builds it) | verify: manual 1. Run the app against a local stack with a profile of 4 slots of 120 minutes. 2. Open Dziś: a day shows 4 slots. 3. Open "Umów termin": hours step by 2 h.

NON-GOALS:
- route_mode, the settings editor (M7), onboarding, restore, devices, any SQL.

VERIFICATION COMMAND: (cd packages/rewizyta_models && dart test) && (cd packages/rewizyta_services && dart test) && (cd packages/rewizyta_blocs && flutter test) && (cd apps/mobile && flutter test) && melos run analyze && melos run layering && melos run format && melos run secrets
```

## Dependencies & Risks

- #40 must merge first (the profile table and repository).
- `PlannerSettings`' asserts run only in debug; the server's checks
  (`slot_minutes > 0`, `travel_speed_kmh > 0`) keep pulled values valid.

## References & Research

- `packages/rewizyta_models/lib/src/planner/planner_settings.dart`
- `packages/rewizyta_services/lib/src/planner/day_plan_service_impl.dart`
- `packages/rewizyta_services/lib/src/appointment/appointments_service_impl.dart`
- `packages/rewizyta_repositories/lib/src/profile/profiles_repository.dart`
- `packages/rewizyta_blocs/lib/src/booking/booking_cubit.dart:144` (reads
  `plans.first.settings`)
- `docs/TRD.md`, "Day planning"; `docs/BACKEND_SCHEMA.md`, "profiles"
- Related PRs: #37, #39, #40
