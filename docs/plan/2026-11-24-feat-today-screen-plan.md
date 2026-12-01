---
title: "feat(app): add the Dziś tab with the day plan, week view and route ordering"
type: feat
date: 2026-11-24
---

## feat(app): add the Dziś tab with the day plan, week view and route ordering - Standard

## Overview

M4 item "Today screen (day plan) and week view" (`docs/IMPLEMENTATION_PLAN.md:64`).
Dziś (`/today`) becomes the first tab and the start screen. It has:

- **Dzień:** a 7-day strip, the overdue-without-booking banner, the next-stop
  card (Zadzwoń, Zapisz wizytę, Nie było klienta), the day's stops in route
  order with drag handles, and "Ułóż trasę najkrócej".
- **Tydzień:** one card per day for the same 7 days.

Scope agreed on 2026-11-24:

- Day, week and drag-and-drop ship in one PR.
- Dojazd is left out; it lands with "Open a stop in maps"
  (`IMPLEMENTATION_PLAN.md:68`).
- Distances are left out too. They move to the geocoding item, because
  nothing has coordinates until then.

The branch also carries the uncommitted Flutter 3.47 → 3.50 upgrade (decided
2026-11-24 to keep it here). It moves Material imports to
`package:material_ui/material_ui.dart`, so new files import that, not
`package:flutter/material.dart`.

## Problem Statement / Motivation

Dziś is "where the working day starts" (`docs/APP_FLOW.md:60`), and two
journeys start there:

- Journey 2, record a visit: Dziś → next-stop card → Zapisz wizytę.
- Journey 4, run the day: Ułóż trasę → Zadzwoń → Zapisz wizytę.

Today a technician can only see a day's bookings inside the booking sheet's day
picker. `DayPlanService` (watch, optimise, reorder) and the `DayPlan` rules
already exist with tests (`IMPLEMENTATION_PLAN.md:65`); no screen uses them yet.

## Proposed Solution

### Data: one planner stream, plus the Terminy streams for rows and banner

`TodayCubit` subscribes to five service streams:

1. `DayPlanService.watchDays(today, 7)`. One stream feeds the strip, the
   selected day and Tydzień, so selecting a day is just an index.
2. `ClientsService.watchClients()`.
3. `EquipmentService.watchAll()`.
4. `CatalogService.watchServiceTypes()`.
5. `AppointmentsService.watchOpenBookings()`.

It waits for all five before the first emit, as `DueCubit` does
(`due_cubit.dart:50-74`). Streams 2–5 serve two purposes:

- **Row subtitle** "town · service": the service types of the client's live
  equipment, each once. That is what the visit sheet ticks. It is a
  `List<ServiceTypeViewModel>` localized in `subtitle(l10n)`, as on the due row.
- **Banner** "N klientów po terminie bez umówionej wizyty ›": the overdue items
  with no booking. Both cubits get their due items from one new static helper,
  so the banner and Terminy's "PO TERMINIE" group agree by construction. The
  helper is `DueListItemViewModel.listFrom(clients, equipment:, serviceTypes:,
  bookings:, today:)` in `due_list_item_view_model.dart`, holding the
  `byClient` grouping and `fromDomain` loop moved out of
  `DueCubit._emitItems` (`due_cubit.dart:66-80`):
  - `DueCubit` sorts its result into the two groups.
  - `TodayCubit` counts `status.kind == DueStatusKind.overdue &&
    bookingAt == null`.

  Clients come from `watchClients()`, because a soft-deleted client keeps live
  equipment. The count is as of today whichever day is selected, and the
  banner is hidden at 0.

### Visit sheet fixes (prerequisites)

- `VisitSheet.show(..., String? appointmentId)` → `VisitFormCubit.init(clientId,
  {visitId, appointmentId})` → `VisitsService.saveVisit(appointmentId: …)`,
  which already takes it (`visits_service.dart:32`). Dziś passes the stop's
  id, so the right appointment is marked done even when the technician edits
  the visit date. The card and the history keep passing null.
- `useRootNavigator: true` in `VisitSheet.show`, as in `BookingSheet.show`
  (`booking_sheet.dart:14-25`). Opened from a tab, the sheet then covers the
  tab bar. Nothing changes for the card, which is already on the root
  navigator.

### View models (`packages/rewizyta_view_models/lib/src/today/`)

- `TodayStopViewModel` (`today_stop_view_model.dart`) has these fields and
  getters:
  - `appointmentId`, `clientId`, `name`, `town`, `phone`
  - `services` (`List<ServiceTypeViewModel>`), `startsAt`, `status`
    (`AppointmentStatus`)
  - `subtitle(l10n)`, like the due row
- `TodayDayViewModel` (`today_day_view_model.dart`) has these fields:
  - `day`
  - `stops`, in route order
  - `doneCount`
  - `canOptimise` (`plan.optimised() != plan`)
  - `isToday`
  - `nextStop`: the first planned stop in route order, only when `isToday`
  - `isAllDone`: today, stops exist, none planned

  It is built with `fromDomain(DayPlan plan, {required DateTime day, required
  DateTime today, equipmentByClient, serviceTypes})`. `DayPlan` doesn't carry
  its date and `watchDays` tells days apart only by index, so the cubit passes
  `today.add(Duration(days: i))`. That is safe because `calendarDay` is a UTC
  date. `isToday` is `day == today`.

### Cubit (`packages/rewizyta_blocs/lib/src/today/`)

`TodayState` is a single class with `copyWith`, because the UI shows several
facts at once:

- `days` (`List<TodayDayViewModel>`, 7 entries)
- `selected` (int)
- `overdueUnbooked` (int)
- `isLoading`

The Dzień / Tydzień toggle is view chrome. It is a field of `TodayView`'s
`State`, not cubit state.

`TodayCubit(DayPlanService, ClientsService, EquipmentService, CatalogService,
AppointmentsService, {DateTime Function()? now})` has these methods:

| Method | Does |
| --- | --- |
| `init()` | Subscribes the five streams; `today = calendarDay(now())`. |
| `selectDay(int)` | State only. A week card tap calls it and switches the view to Dzień. |
| `optimise()` | `DayPlanService.optimiseDay(selected day)`, then `emitSignal(const RouteOptimised())` → toast "Trasa ułożona". |
| `moveStop(String appointmentId, int to)` | Moves the stop in the cached `List<DayPlan>` and emits the reordered state before the await. `ReorderableListView` expects the new order on the frame of the drop; otherwise the row snaps back until drift echoes the write. Then `DayPlanService.reorder(day, ids)`; on failure it re-emits from the cache and calls `emitError`. |
| `restoreClient(String id)` | The "Cofnij" after a client is deleted on a card opened from Dziś (`openClientCard` requires it), as in `due_cubit.dart:46-53`. |
| `markNoShow(String appointmentId)` | `AppointmentsService.setStatus(id, noShow)`, then `emitSignal(NoShowMarked(id))`. |
| `undoNoShow(String appointmentId)` | `setStatus(id, planned)`; the page passes the id from the signal's "Cofnij". |
| `refreshDay()` | Called on app resume. If `calendarDay(now())` changed, re-subscribes `#days` and sets `selected = 0`. |

`TodaySignal` is a `sealed class` with `RouteOptimised` and
`NoShowMarked(appointmentId)`. Errors go through
`emitError(LocalizedException.create(e))`, `isClosed` is checked after every
await, and streams go through `SubscriptionManagerMixin`.

### Route, tab and back

- `apps/mobile/lib/router/routes/routing/today_route.dart`: `TodayRoute` at
  `/today` → `TodayPage`.
- `AppTab.today` goes first in `app_shell.dart`, and its branch goes first in
  `routes.dart`. `Routes.initialLocation` becomes `const TodayRoute().location`.
- **Back** (`APP_FLOW.md:69-71`): `AppShell` wraps its `Scaffold` in
  `PopScope(canPop: current == AppTab.today)`. On a blocked pop it calls
  `onSelect(AppTab.today)`. It goes in `AppShell` rather than the builder in
  `routes.dart` so that `app_shell_test.dart` can test it. A route pushed
  inside a branch (Więcej → Usługi i cykle) still pops first: go_router 18.1.4
  runs `maybePop()` on the branch navigator before the root
  (`delegate.dart:56-79`). The test builds a small `GoRouter` with
  `StatefulShellRoute.indexedStack` around `AppShell`, stub branch pages and
  one pushed sub-route, as `due_page_test.dart` builds its router, and drives
  it with `tester.binding.handlePopRoute()`.
- Banner and empty state: `const DueRoute().go(context)`. That is a branch
  switch, so back from Terminy lands on Dziś.

### Page (`apps/mobile/lib/pages/today/today_page.dart`)

`TodayPage` provides the cubit. `TodayView` (`@visibleForTesting`, stateful)
mixes in `ErrorHandlerStateMixin` and `SignalHandlerStateMixin`, and holds the
Dzień / Tydzień toggle. It creates an
`AppLifecycleListener(onResume: cubit.refreshDay)` in `initState` and disposes
it in `dispose`. A row tap calls `openClientCard(context, id, onUndo: () =>
cubit.restoreClient(id))`.

- **Header:** title "Dziś". The subtitle is "28.09 · 4 wizyty · 1 zrobione" for
  the selected day, with "· 0 zrobione" dropped. Below it, a Dzień / Tydzień
  `SegmentedButton`.
- **Dzień:**
  - **Strip:** 7 chips (`pn` / `25`, a dot when the day has stops), scrolling
    horizontally so it survives 200% text. Each chip's semantic label is
    "wtorek 25.11, 3 wizyty" with a selected state; the label is also the
    Maestro selector.
  - **Banner:** shown when `overdueUnbooked > 0`.
  - **Stops:** one `ReorderableListView` with the strip and the banner as its
    `header`, holding all the selected day's stops in route order and keyed
    by appointment id.
    - **Next stop.** When the day is today, the next stop renders as the card
      (white, 1.5 px ink border, radius 14, "NASTĘPNA"). Its buttons are
      Zadzwoń (only with a phone), Zapisz wizytę (`VisitSheet.show(clientId,
      appointmentId)`) and Nie było klienta. A `Wrap` stacks them at large
      text. Because the card is an item of the same list, dragging a row above
      it makes that row the next stop.
    - **Other stops** render as rows: mono time, name, "town · service", and a
      trailing "zrobione" / "nie było" tag. A tap opens Klient
      (`openClientCard`).
    - **Drag:** `buildDefaultDragHandles: false`, so nothing drags on a
      long press. Every stop gets a `ReorderableDragStartListener` handle
      (immediate drag). `onReorderItem: (from, to) =>
      cubit.moveStop(stops[from].appointmentId, to)`: `onReorder` is
      deprecated in this SDK, and `onReorderItem` already passes the adjusted
      index.
  - **Footer:** "Ułóż trasę najkrócej" when `canOptimise`.
  - **All done:** on a today with no planned stop the card becomes the
    all-done line and the rows stay.
  - **Empty day:** "Wolne." + "Otwórz terminy".
- **Tydzień:** 7 cards. A card is "{weekday} {dd.MM}" with "{n} wiz." or
  "wolne", then rows of time and "name · town". A tap selects that day in
  Dzień. Today's header uses `selectedBackground` (`DESIGN_BRIEF.md:86`).

```dart
// apps/mobile/lib/pages/shell/app_shell.dart, build
return PopScope(
  canPop: current == AppTab.today,
  onPopInvokedWithResult: (didPop, _) {
    if (!didPop) onSelect(AppTab.today);
  },
  child: Scaffold(...),
);
```

```dart
// packages/rewizyta_blocs/lib/src/today/today_cubit.dart
Future<void> moveStop(String appointmentId, int to) async {
  final index = state.selected;
  final plans = _plans;
  // Null between refreshDay and the new week's first emission.
  if (plans == null) return;
  final stops = [...plans[index].stops];
  final from = stops.indexWhere((stop) => stop.appointment.id == appointmentId);
  if (from < 0) return;
  stops.insert(to, stops.removeAt(from));
  // Emitted before the write: the list must show the drop on this frame.
  _emitDays([...plans]..[index] = DayPlan(stops: stops, settings: plans[index].settings));
  try {
    await _dayPlanService.reorder(_dayAt(index), [for (final s in stops) s.appointment.id]);
  } on Exception catch (error) {
    if (isClosed) return;
    _emitDays(plans);
    emitError(LocalizedException.create(error));
  }
}
```

### Decisions recorded

- **No distances in this PR.** No client has coordinates and `home` is null
  until M7, so every km figure would be dead code. That covers the
  subtitle's "ok. {km} km", the rows' "{km} km", the week cards' km and "· {x}
  km mniej". They ship with "Geocode the client's address on save"
  (`IMPLEMENTATION_PLAN.md:66`), whose text gains "and show the km on Dziś".
  That item's design notes: a nullable known-route total in `DayPlan` (null
  unless every stop is located and a leg is known, never 0 for unknown), and
  the saving as that total minus `optimised().totalKm`.
- **Days covered.** The strip and Tydzień show today plus 6 days, the same
  range as the booking sheet. There is no paging and no past days.
- **Past bookings stay stale.** A planned appointment from an earlier day is
  never shown again. Neither Dziś, the card nor Terminy shows it, and
  `_openBooking` ignores it, so the client returns to Terminy and the banner.
  Recording the visit with that date from the card's sheet still marks it
  done. This withdraws the note in the due-list plan that "the no-show control
  on Dziś will clean those up"; a cleanup (auto no-show at midnight, or a
  "Zaległe" list) is a later item.
- **Route mode.** No route-mode field is added. Nothing optimises on its own:
  dragging writes `route_position`, and "Ułóż trasę" overwrites it on demand.
  That covers the `manual` and `nearest_neighbour` behaviours without a
  setting until M7 needs one. Update `TRD.md:186` and `:209-210`.
- **Who can be dragged.** Every stop can be dragged, including done, no-show
  and time-fixed ones. `ReorderableListView` puts its move actions on every
  item anyway, so limiting the handles would leave dead actions on the pinned
  rows. `DayPlan.isPinned` only constrains the optimiser, `reorder` accepts
  any id, and a technician's own drag is a deliberate choice. The cubit only
  checks that the id exists.
- **Drag accessibility.** `ReorderableListView` gives each item Flutter's
  localized "Przenieś w górę / w dół / na początek / na koniec" semantic
  actions, so TalkBack and Switch Access can reorder without dragging, and
  "Ułóż trasę" is the one-tap alternative. There are no extra visible
  up/down buttons, so the 64 px rows stay uncluttered. The handle drag starts
  on touch and default long-press handles are off, so the "no swipe or long
  press alone" rule (`DESIGN_BRIEF.md`) holds.
- **Journeys 2 and 4 in Maestro.** The card exists only today, and booking
  offers only future hours inside 08:00–16:00, so a CI run can't
  deterministically get a stop on today. `today.yaml` covers Dziś through a
  booking for tomorrow: the empty state, the strip, the row and Tydzień. The
  card path (Zapisz wizytę, Nie było klienta), drag and "Ułóż trasę" are
  covered by cubit and widget tests with an injected `now`, plus the manual
  check in Success Criteria. Strip chips are matched with a date-free regex
  (`"(?s).*, 1 wizyt.*"`).
- **The card exists only for today.** On other days every stop is a row,
  because "Zapisz wizytę" can't date a visit in the future. A planned stop
  whose hour has passed stays the next stop until it is closed.
- **No-show** is a button on the card, not a row action or a swipe. It only
  goes from planned to no-show, with a "Cofnij" snackbar that sets it back to
  planned. A no-show stop keeps its slot and is pinned (`DayPlan.isPinned`).
  Cancelling stays in the booking sheet, reached from Klient; a cancelled
  stop drops off Dziś.
- **"Ułóż trasę"** shows whenever the order would change, on any day of the
  strip, because planning tomorrow in the evening is the main use. Without
  coordinates it orders by start time.
- **Midnight.** On resume after the date changed, Dziś goes back to today.
- **Empty-state copy.** `APP_FLOW.md:80` ("Wolne." + "Otwórz terminy") wins
  over `:138` ("Na dziś nic – zobacz Terminy"); fix `:138`. With no clients
  at all, Dziś still says "Wolne."; onboarding (M7) handles first run.
- **No warning for an overbooked day** (`slotsLeft < 0`, `!fitsWorkingHours`)
  in this PR.

### Copy to confirm against the prototype

The design export (`docs/private/design/`) is not on this machine. These
strings are drafts and need checking before merge:

- `todayAllDone`: "Wszystko zrobione."
- `todayNoShow`: "Nie było klienta"
- `todayNoShowTag`: "nie było"
- `todayNoShowMarked`: "Oznaczono: nie było klienta."
- `todayLoadFailed`: "Nie udało się wczytać planu."
- `todayNextStop`: "NASTĘPNA"
- Strip chip semantics: "{weekday} {date}, {count} wizyt"
- Week card count: "{n} wiz." (taken from the booking sheet)

The rest come from `APP_FLOW.md:80-81` / `:140` as written:

- "Dzień", "Tydzień", "Wolne.", "Otwórz terminy"
- "Ułóż trasę najkrócej", "Trasa ułożona", "zrobione", "wolne"
- The banner plural

Every new count uses an ICU `plural` with `one` / `few` / `many` / `other`
(`DESIGN_BRIEF.md`, "Copy").

## Technical Considerations

- **Layering.** The cubit injects services only. The view models and the
  shared due helper live in `rewizyta_view_models`. DI changes add one
  `registerFactory<TodayCubit>` to `dependencies.dart`. `melos run layering`
  checks this.
- **Offline.** All data comes from drift streams. Every write is one service
  call that already writes the outbox in its transaction (`reorder`,
  `optimiseDay`, `setStatus`, `saveVisit`).
- **Midnight rollover.** `refreshDay()` runs on resume only, with no timer.
  A screen left in the foreground across midnight stays on the old day until
  the app is resumed or the tab rebuilt. Name that limit in a plain comment.
- **Performance.** Five streams, the same scale as Terminy. `optimised()` is
  O(n²) over a handful of stops and runs once per day per emission, for
  `canOptimise`.
- **Shell index shift.** Putting Dziś first moves every `AppTab` index.
  `app_shell_test.dart`, any `goBranch(index)` and the Maestro tab matchers
  (`"(?s)Terminy.*"` merges "Karta 2 z 4") must follow.
- **Accessibility.** The design must survive 200% text: the strip scrolls, the
  card's buttons wrap, and rows have minimum heights, not fixed ones. Tags read
  their words. The banner's "›" gets a semantic label.

## Implementation Phases

The codebase must compile and pass its tests after every phase. Phases are not
committed automatically: leave them uncommitted until asked.

### Phase 1: Prerequisites

- **Status:** Done
- **Scope:** This phase covers:
  - The visit sheet: an `appointmentId` field on `VisitSheet` passed to
    `init`, a `show(..., appointmentId)` parameter, and `useRootNavigator`.
  - Extracting `DueListItemViewModel.listFrom`, with `DueCubit` using it.
  - A baseline run first: `melos run gen && melos run l10n && melos run
    analyze && melos run test` on the Flutter 3.50 tree, so the upgrade's own
    failures are found before any feature code.
- **Files touched:** `packages/rewizyta_blocs/lib/src/visit_form/visit_form_cubit.dart`,
  `packages/rewizyta_blocs/test/visit_form_cubit_test.dart`,
  `apps/mobile/lib/pages/visits/visit_sheet.dart`,
  `apps/mobile/test/pages/visits/visit_sheet_test.dart`,
  `packages/rewizyta_view_models/lib/src/due/due_list_item_view_model.dart`,
  `packages/rewizyta_view_models/test/due_list_item_view_model_test.dart`,
  `packages/rewizyta_blocs/lib/src/due/due_cubit.dart`
- **Acceptance criteria:**
  - The visit form passes `appointmentId` to `saveVisit`.
  - `VisitSheet(appointmentId:)` reaches `init`.
  - `listFrom` drops deleted and not-due clients and carries `bookingAt`.
  - `due_cubit_test.dart` passes unchanged.
- **Validation:** `cd packages/rewizyta_view_models && flutter test test/due_list_item_view_model_test.dart && cd ../rewizyta_blocs && flutter test test/visit_form_cubit_test.dart test/due_cubit_test.dart && cd ../../apps/mobile && flutter test test/pages/visits/visit_sheet_test.dart`

### Phase 2a: Today data and state

- **Status:** Done
- **Scope:** Adds `TodayStopViewModel` and `TodayDayViewModel`, plus
  `TodayCubit` (`init`, `selectDay`, `optimise`, `refreshDay`,
  `restoreClient`) with its state, signals and DI registration. There is no UI
  yet.
- **Files touched:** `packages/rewizyta_view_models/lib/src/today/today_stop_view_model.dart`,
  `today_day_view_model.dart`,
  `packages/rewizyta_view_models/test/today_stop_view_model_test.dart`,
  `today_day_view_model_test.dart`,
  `packages/rewizyta_blocs/lib/src/today/today_cubit.dart`, `today_state.dart`,
  `today_signal.dart`, `packages/rewizyta_blocs/test/today_cubit_test.dart`,
  both barrels, `apps/mobile/lib/app/dependency/dependencies.dart`
- **Acceptance criteria:** the cubit tests cover:
  - waiting for all five streams;
  - the banner count, excluding deleted clients, booked clients and the
    `today` / `none` statuses;
  - the next stop only on today, with the day dates from the index;
  - the all-done state;
  - `refreshDay` across midnight;
  - stream errors, and a failing `optimise` or `restoreClient`, going through
    `emitError`.
- **Validation:** `cd packages/rewizyta_view_models && flutter test test/today_stop_view_model_test.dart test/today_day_view_model_test.dart && cd ../rewizyta_blocs && flutter test test/today_cubit_test.dart && cd ../.. && melos run layering`

### Phase 2b: Start-screen switch

- **Status:** Done (the Maestro flows were edited but not run: no emulator was attached)
- **Scope:** This phase does the start-screen switch:
  - `TodayRoute`, with `AppTab.today` first and the start location on `/today`.
  - The `PopScope` back handling in `AppShell`, tested through a `GoRouter`
    harness in `app_shell_test.dart`.
  - A minimal `TodayPage`: title plus the empty state.
  - The four existing Maestro flows tapping `"(?s)Klienci.*"` after launch,
    with their tab matchers rechecked.
- **Files touched:** `apps/mobile/lib/router/routes/routing/today_route.dart`,
  `routes.dart`, `apps/mobile/lib/pages/shell/app_shell.dart`,
  `apps/mobile/lib/pages/today/today_page.dart`,
  `apps/mobile/test/pages/shell/app_shell_test.dart`,
  `apps/mobile/test/pages/today/today_page_test.dart`, `app_pl.arb`,
  `apps/mobile/.maestro/{booking,catalog,clients,due_booking}.yaml`
- **Acceptance criteria:**
  - The app opens on Dziś.
  - Back on a tab root goes to Dziś, a route pushed inside Więcej pops first,
    and back on Dziś leaves the app.
  - The four flows pass.
- **Validation:** `melos run gen && melos run l10n && cd apps/mobile && flutter test test/pages/shell/ test/pages/today/`, then `manual 1. Start an Android emulator. 2. melos run e2e. 3. booking, catalog, clients and due_booking pass.`

### Phase 2c: Dzień page

- **Status:** Done (also touched `rewizyta_view_models`: `TodayDayViewModel` gained
  `dayMonth`, `weekday`, `subtitle` and `stripLabel`, and `formatWeekdayLong` joined
  `booking_formatter.dart`, so the strip and subtitle are formatted and tested there)
- **Scope:** Builds the full Dzień view:
  - The strip, the banner and the next-stop card (Zadzwoń, Zapisz wizytę).
  - The rows in a keyed `ReorderableListView` with
    `buildDefaultDragHandles: false`, with no handles yet.
  - The "Ułóż trasę" footer and the all-done state.
  - The l10n strings.
  - The `AppLifecycleListener` wiring.
- **Files touched:** `today_page.dart`, `today_page_test.dart`, `app_pl.arb`
- **Acceptance criteria:**
  - The TodayView criteria in Success Criteria, except the parts covered by
    Phases 3–5.
  - A paused → resumed lifecycle change calls `refreshDay()`.
  - Zapisz wizytę calls a mock `VisitFormCubit.init(clientId,
    appointmentId: stopId)`, registered through `_TestDependencies` as in
    `client_detail_page_test.dart`.
- **Validation:** `melos run l10n && cd apps/mobile && flutter test test/pages/today/`

### Phase 3: Tydzień

- **Status:** Done (new strings `todayDayView`, `todayWeekView`, `todayWeekCount`,
  `todayWeekFree`; "{n} wiz." / "wolne" are their own keys, not the booking sheet's)
- **Scope:** Adds the Dzień / Tydzień toggle (view state) and the 7 day cards;
  a card tap selects that day in Dzień.
- **Files touched:** `today_page.dart`, `today_page_test.dart`, `app_pl.arb`
- **Acceptance criteria:**
  - A widget test shows "wolne" on an empty day and "{n} wiz." on a booked
    one.
  - Tapping a card switches to Dzień on that day.
- **Validation:** `melos run l10n && cd apps/mobile && flutter test test/pages/today/`

### Phase 4: Drag-and-drop

- **Status:** Done (each handle sits outside its stop's tap target, so touching
  it never opens Klient; `moveStop` puts the old order back on failure only if no
  database emission arrived in between)
- **Scope:** Adds a handle on every stop, `buildDefaultDragHandles: false`,
  `onReorderItem`, and `TodayCubit.moveStop` (an optimistic emit, then
  `DayPlanService.reorder`).
- **Files touched:** `today_cubit.dart`, `today_page.dart`, the cubit and page
  tests
- **Acceptance criteria:**
  - Cubit tests:
    - moving `a` to 1 in `[a,b,c]` emits and sends `[b,a,c]`;
    - the reordered state is emitted before `reorder` completes;
    - an unknown id does nothing;
    - a failing `reorder` re-emits the old order and calls `emitError`.
  - Widget test: every row has a handle, and a long press does not start a
    drag.
- **Validation:** `cd packages/rewizyta_blocs && flutter test test/today_cubit_test.dart && cd ../../apps/mobile && flutter test test/pages/today/`

### Phase 5: No-show, e2e and docs

- **Status:** Done (`today.yaml` written but not run: no emulator was attached; the
  due-list plan's "no-show control will clean those up" note is marked withdrawn.
  Review fixes: `TodayStopStatus` in `rewizyta_view_models` replaces
  `AppointmentStatus` on `TodayStopViewModel`; a failed load shows `todayLoadFailed`
  and "Otwórz terminy" instead of a blank body; the week header drops
  `Colors.transparent`)
- **Scope:** This phase covers:
  - "Nie było klienta" on the card, with the "Cofnij" snackbar carrying the
    stop's id.
  - The `today.yaml` Maestro flow: Dziś empty ("Wolne."), a client booked for
    tomorrow, Dziś → tomorrow's chip → the row → Tydzień shows the client.
    Fresh bookings have no route position and already sit in hour order, so
    "Ułóż trasę" never shows without a drag, which Maestro can't do reliably.
  - The doc updates.
- **Files touched:** `today_cubit.dart`, `today_page.dart`, tests, `app_pl.arb`,
  `apps/mobile/.maestro/today.yaml`, `docs/IMPLEMENTATION_PLAN.md`,
  `docs/APP_FLOW.md`, `docs/TRD.md`
- **Acceptance criteria:** see Success Criteria.
- **Validation:** the VERIFICATION COMMAND below.

## Success Criteria

```success-criteria
GOAL: Dziś is the first tab and the start screen. It shows the selected day's stops in route order with the next-stop card today, a 7-day strip, the overdue-without-booking banner and a Tydzień view; the technician can record a visit or a no-show from the card and reorder stops by drag or "Ułóż trasę najkrócej".

SUCCESS CRITERIA:
- DueListItemViewModel.listFrom is the one due-item builder: DueCubit uses it and its tests still pass | verify: cd packages/rewizyta_view_models && flutter test test/due_list_item_view_model_test.dart && cd ../rewizyta_blocs && flutter test test/due_cubit_test.dart
- TodayDayViewModel.fromDomain takes its day, sets isToday, nextStop only on today (the first planned stop in route order), isAllDone and canOptimise; TodayStopViewModel builds "town · service" from the client's live equipment | verify: cd packages/rewizyta_view_models && flutter test test/today_day_view_model_test.dart test/today_stop_view_model_test.dart
- VisitFormCubit passes appointmentId through to VisitsService.saveVisit, and VisitSheet(appointmentId:) reaches init | verify: cd packages/rewizyta_blocs && flutter test test/visit_form_cubit_test.dart && cd ../../apps/mobile && flutter test test/pages/visits/visit_sheet_test.dart
- TodayCubit waits for all five streams; the banner counts live overdue clients without an open booking (not deleted, booked, today or none); selectDay changes state only; optimise calls optimiseDay and signals RouteOptimised; moveStop emits the new order before reorder completes, sends the full order, ignores an unknown id and re-emits the old order on failure; markNoShow signals NoShowMarked(id), and after two marks the first undoNoShow(id) restores the first; restoreClient calls ClientsService.restoreClient; refreshDay re-subscribes after midnight and selects today; stream errors and every failing write go through emitError | verify: cd packages/rewizyta_blocs && flutter test test/today_cubit_test.dart
- TodayView renders the subtitle without "0 zrobione", the strip with semantic labels, the banner only above 0, the card only on today with Zadzwoń hidden without a phone, rows with "zrobione"/"nie było" tags and a drag handle on every row (no long-press drag), "Wolne." + "Otwórz terminy" on an empty day, the all-done line, the optimise button only when canOptimise, Tydzień cards, and no overflow at TextScaler.linear(2); a resume calls refreshDay | verify: cd apps/mobile && flutter test test/pages/today/today_page_test.dart
- Zapisz wizytę on the card opens VisitSheetView and calls VisitFormCubit.init with the stop's appointment id; a row tap opens the client card | verify: cd apps/mobile && flutter test test/pages/today/today_page_test.dart
- The shell has four tabs with Dziś first; through a GoRouter harness, back on a tab root goes to Dziś, a pushed route inside a branch pops first, and back on Dziś is allowed | verify: cd apps/mobile && flutter test test/pages/shell/app_shell_test.dart
- The app starts on /today | verify: grep -q "TodayRoute().location" apps/mobile/lib/router/routes/routing/routes.dart
- Generated code is current, the workspace analyzes clean, keeps the layering, and every test passes | verify: melos run gen && melos run l10n && melos run analyze && melos run layering && melos run test
- The existing Maestro flows still pass, and a new flow sees "Wolne." on Dziś, books a client for tomorrow, selects tomorrow in the strip (date-free selector), sees the stop row, switches to Tydzień and sees the client | verify: manual 1. Start an Android emulator. 2. Run `melos run e2e`. 3. All five flows pass (booking, catalog, clients, due_booking, today).
- Journey 2 works on a real day: a client booked for later today appears as the next-stop card; Zapisz wizytę marks it "zrobione" and the next stop takes the card; "Nie było klienta" tags it "nie było" and "Cofnij" restores it; dragging a row above the card makes it the card | verify: manual 1. Run the app before 15:00. 2. Add two clients and book both today. 3. Do each step on Dziś and check the result.
- Docs match the code: IMPLEMENTATION_PLAN.md:64 ticked with a dated note, and the stale notes at :56 ("Opening the sheet from Dziś comes with M4"), :57 ("Klienci stays the start screen until Dziś"), :62 ("a no-show control (Dziś)") and :65 ("Drag handles … land with the Today screen") updated, and :66 (geocoding) gains the km display; APP_FLOW.md's status paragraph names Dziś and :138 matches :80; TRD.md says no route-mode field exists yet | verify: grep -q "\[x\] Today screen" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Klienci stays the start screen until Dziś" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Na dziś nic – zobacz Terminy" docs/APP_FLOW.md

NON-GOALS:
- Any km figure on Dziś: subtitle, rows, week cards, "· {x} km mniej" (with geocoding, M4).
- Dojazd and "~km, ~min" between stops (M4 "Open a stop in maps").
- A route-mode setting, planner settings editor, home location (M7).
- Past days on the strip, or cleaning up past planned appointments.
- Booking proposals (M4), the overbooked-day warning, the "Bez zasięgu" banner (M5).
- Cancelling or rebooking from a Dziś row (Klient has it).

VERIFICATION COMMAND: melos run gen && melos run l10n && cd packages/rewizyta_view_models && flutter test test/due_list_item_view_model_test.dart test/today_day_view_model_test.dart test/today_stop_view_model_test.dart && cd ../rewizyta_blocs && flutter test test/visit_form_cubit_test.dart test/due_cubit_test.dart test/today_cubit_test.dart && cd ../../apps/mobile && flutter test test/pages/today/today_page_test.dart test/pages/visits/visit_sheet_test.dart test/pages/shell/app_shell_test.dart && cd ../.. && grep -q "TodayRoute().location" apps/mobile/lib/router/routes/routing/routes.dart && melos run analyze && melos run layering && melos run test && grep -q "\[x\] Today screen" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Klienci stays the start screen until Dziś" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Na dziś nic – zobacz Terminy" docs/APP_FLOW.md
```

## Success Metrics

- Journey 2 takes 2 taps from launch: Zapisz wizytę → Zapisz.
- Journey 4's ordering takes 1 tap: Ułóż trasę najkrócej.

## Dependencies & Risks

- **Depends only on merged work:**
  - `DayPlanService` / `DayPlan` (M4, 2026-11-12)
  - `BookingSheet` and `AppointmentsService` (#26)
  - `watchOpenBookings` (#27)
- **The uncommitted Flutter 3.50 upgrade** rides on this branch. Phase 1
  starts with a baseline run, so the upgrade's failures are not mistaken for
  this feature's. `CLAUDE.md` notes that the site's `sites:get` does not
  resolve on Dart 3.14, so `melos run check` and `melos bootstrap`'s hook fail
  for the site. Use the app-only commands above.
- **`PopScope` in the shell.** The installed go_router (18.1.4) pops the branch
  navigator before the root, so a route pushed inside a tab pops first. Phase
  2b's `GoRouter`-harness test pins that down if go_router changes.
- **Risk: `ReorderableListView` with a card item and a header.** Items need
  stable keys (the appointment id). `moveStop` emits the new order on the drop
  frame, so the row doesn't snap back. A drift echo that arrives mid-drag
  rebuilds the list with the same order.
- **Risk: Maestro start-screen change.** All four flows expect the Klienci
  empty state at launch, and all are fixed in Phase 2b. Tab matchers shift
  ("Karta 2 z 4").
- **Risk: copy.** The strings listed above are drafts until checked against
  the prototype.
- **Size.** This is the largest app PR so far. The phases let the tail
  (Phases 4–5) be cut into a follow-up if review stalls.

## References & Research

- Planner rules and service: `packages/rewizyta_models/lib/src/planner/day_plan.dart`,
  `packages/rewizyta_services/lib/src/planner/day_plan_service.dart`,
  `day_plan_service_impl.dart:27-45` (`watchDays`)
- Multi-stream cubit to copy: `packages/rewizyta_blocs/lib/src/due/due_cubit.dart:25-80`
- Due rule for the banner: `packages/rewizyta_view_models/lib/src/due/due_list_item_view_model.dart:25-50`,
  `due_status_view_model.dart:15-37`
- Sheets on the root navigator: `apps/mobile/lib/pages/booking/booking_sheet.dart:14-25`;
  visit sheet: `apps/mobile/lib/pages/visits/visit_sheet.dart:14-24`
- Visit save takes an appointment: `packages/rewizyta_services/lib/src/visit/visits_service.dart:25-33`;
  cubit call site: `packages/rewizyta_blocs/lib/src/visit_form/visit_form_cubit.dart:31`, `:81-85`
- Shell and routes: `apps/mobile/lib/pages/shell/app_shell.dart`,
  `apps/mobile/lib/router/routes/routing/routes.dart`
- Stops query (drops deleted clients): `packages/rewizyta_repositories/lib/src/appointment/appointments_repository_impl.dart:35-54`
- Spec: `docs/APP_FLOW.md:60`, `:69-71`, `:80-81`, `:112-118`, `:136-141`;
  `docs/DESIGN_BRIEF.md:86-89`, `:155-163`; `docs/TRD.md:176-216`
- Related PRs: #26 (booking from the card), #27 (bookings on the due list)
