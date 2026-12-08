---
title: "refactor(app): split the page files and scope the rebuilds"
type: refactor
date: 2026-12-08
---

## refactor(app): split the page files and scope the rebuilds

## Overview

A behaviour-preserving refactor of `apps/mobile/lib/pages/`. Every page file
becomes `XPage` + `XView` + the `Scaffold`, with each cubit-reading widget in
its own file under `pages/<feature>/widgets/`, each with a selector on the one
slice of state it shows, and every widget two screens share lifted into a new
`packages/rewizyta_widgets` (decided 2026-12-08). No cubit API changes, no new
strings, no new third-party dependencies. The rules it applies are in `CLAUDE.md`, "Conventions – the
Flutter side" (Page pattern, Rebuild scope, Lists are lazy), written
2026-12-08: the selector-wrapper plus private-renderer
pair is Catalyst Voices' ADR 0010 ("Separation of concerns for bloc
state-dependent widgets"), the line caps are ours.

The existing page tests are the contract: they pump `XView` under
`BlocProvider.value` with a `MockCubit` and assert text and semantics, so a
split that keeps every widget under `XView` passes them unchanged. A phase is
done when they pass without edits, `melos run analyze` and `melos run
layering` are clean, and the Maestro flows of the touched screens pass
(`melos run e2e` with an emulator up). Not `melos run check`: it fails at
version solving on Dart 3.14 because of the site, unrelated to this work.

## Problem Statement / Motivation

Measured 2026-12-08 over `apps/mobile/lib` (4 508 lines, generated files
excluded):

| File | Lines | Classes |
|---|---|---|
| `pages/today/today_page.dart` | 669 | 15 |
| `pages/clients/client_detail_page.dart` | 345 | 8 |
| `pages/clients/client_form_page.dart` | 332 | 7 |
| `pages/catalog/catalog_page.dart` | 232 | 8 |
| `pages/sign_in/sign_in_page.dart` | 219 | 5 |
| `pages/visits/visit_sheet.dart` | 212 | 6 |
| `pages/booking/booking_sheet.dart` | 202 | 5 |

The size is the symptom. The cause is where the builders sit: in the page
files there are 7 `BlocBuilder`s and 3 `context.watch`es, every one of them
wrapped around the `Scaffold` or the whole form, and a single
`context.select`. What that costs here:

- **Dziś** rebuilds its `Scaffold`, app bar, strip, banner, every stop row and
  the week cards on every emission of `TodayCubit`, which merges five streams
  (plans, clients, equipment, service types, bookings) and emits on each. The
  Dzień / Tydzień toggle is a `setState` on the view that owns the
  `Scaffold`, so a toggle tap rebuilds the page too.
- **Every form** (`ClientFormPage`, `SignInPage`, `VisitSheet`,
  `ServiceTypeSheet`) emits on each keystroke (`cubit.update(name: …)`) and
  rebuilds all its fields, chips and buttons from a builder around the whole
  form. `BookingSheet` does the same on each chip tap.
- **The strips** (the Dziś day strip, the booking day picker) are a
  `SingleChildScrollView` over a `Row` of chips, which builds and lays out
  every chip. **The lists** (`DuePage`, `CatalogPage`, the client card, the
  week view) are `ListView(children: [for …])`: that constructs every row
  widget up front and builds them lazily, which is fine for a fixed handful
  (the seven week cards) and wrong for what grows (the due rows, a client's
  visit history). `ClientsPage` already uses `ListView.separated`, but its
  search `TextField` sits inside the `BlocBuilder`, so each keystroke
  rebuilds the field that took it.

Nothing is slow yet at this data size. The point is that the pattern is
set before M6 and M7 add screens, and that a 669-line file with 15 classes
is hard to change safely.

## What the selectors can select

`BlocSelector` and `context.select` compare the selected value with `==`, and
a selector runs against the new state for every mounted widget before any
parent rebuilds. Checked 2026-12-08 in the states and cubits:

- Every view model in `rewizyta_view_models` is Equatable, so a
  `TodayDayViewModel`, a `BookingDayViewModel`, a `ClientFormEquipmentRow` or
  a `ClientDetailViewModel` has value equality and is a good selection.
- Six states have a `copyWith` that keeps the instance of a list it does not
  replace (`TodayState`, `ClientsState`, `ClientFormState`, `SignInState`,
  `ServiceTypeFormState`, `VisitFormState`), so there a list *field*
  (`ClientsState.items`, `ClientFormState.serviceTypes`,
  `VisitFormState.ticked`) is a fine selection: identity holds until the
  cubit replaces it, which is exactly when the widget must rebuild.
- Lists built fresh on every emission: `TodayState.days`
  (`TodayCubit._emitState`), and everything in `BookingState`, `DueState` and
  `CatalogState`, whose cubits construct a new state with new lists each time
  (no `copyWith`). A selector on such a list fires on every emit. Select the
  item instead, `days.elementAtOrNull(index)`, with a null branch: never
  `days[index]`, because `TodayCubit.refreshDay` emits `days: const []` while
  the chips are still mounted, and the selector would throw. Where the whole
  list is what the widget renders (the due groups, the catalog), a
  `BlocBuilder` on the body is the honest tool.
- `ClientsState.visibleItems` and `ClientFormState.serviceTypesFor(row)`
  build a new list per call: select `(items, query)` and
  `(row, serviceTypes)` and compute in the private renderer.

## Proposed Solution

Seven pull requests: the shared package first, then the screens biggest
first, the guard last. Each lists the files it ends with and the selector of
each widget. Private renderers (`_X`) are not listed; each public widget in
`widgets/` has one unless it is trivial.

### PR 1 – `packages/rewizyta_widgets`

The shared widgets package, a workspace member
(`workspace:` in the root `pubspec.yaml`), depending on `flutter`,
`material_ui`, `rewizyta_view_models` and `rewizyta_localization` and never
on `rewizyta_blocs`, `rewizyta_services`, `rewizyta_repositories` or the
app. `lib/rewizyta_widgets.dart` is the one public file; `lib/src/<topic>/`
underneath.

- `lib/src/theme/`: `app_theme.dart` and `app_colors.dart` move here from
  `apps/mobile/lib/app/theme/` (`AppTheme`, `AppColors`, `AppSpacing`,
  `AppRadius`, `AppFonts` and the `context.appColors` / `context.colorScheme`
  / `context.textTheme` extensions), because the widgets need them and a
  package cannot import the app. The IBM Plex font files and their
  `fonts:` entry stay in the app's `pubspec.yaml`: a family the app registers
  is global to the engine, so the theme only names it. `app_theme_test.dart`
  moves with it. One package holds theme and widgets; a `rewizyta_theme`
  split waits for a second consumer.
- `lib/src/tags/`: `DueStatusTag`, `BookingTag`. `lib/src/forms/`:
  `LabeledField`. `lib/src/navigation/`: `BackLink`. These four are
  `apps/mobile/lib/common/widgets/` today, used by two to five screens each
  and tested only through the page tests; each gets a widget test in the
  package (`test/helpers/pump_app.dart` there pumps a `MaterialApp` with
  `AppTheme.light()` and the localization delegates). `common/widgets/` is
  then deleted; `common/launch_external.dart` and `common/handlers/` stay in
  the app (a `url_launcher` helper with a snackbar, and the cubit-facing
  mixins).
- Imports in the app and its tests move from `rewizyta/app/theme/…` and
  `rewizyta/common/widgets/…` to `package:rewizyta_widgets/rewizyta_widgets.dart`.
- `tool/check_layering.sh` gains check 6: `rewizyta_widgets` imports neither
  `rewizyta_(blocs|services|repositories)`, bloc nor `package:rewizyta/`, and
  no package below the app imports `rewizyta_widgets`.
- `CLAUDE.md`: a repo-map row for the package (shared UI: theme plus every
  widget two or more screens use; flutter, material_ui), `widgets` added to
  hard rule 10 beside `view_models` (`app → widgets → view_models`, never up
  to `blocs`), and the Theming bullet pointing at the package.
- `melos bootstrap`, then `melos run analyze`, `layering`, `test`.

All widgets two screens share are created and wired in this PR, so the screen
PRs after it touch disjoint files. `ChipStrip` is created and tested here and
wired by the two PRs that own the strips (it takes a `prototypeLabel` and
measures an invisible chip, so no height arithmetic):

| Widget | Replaces |
|---|---|
| `SectionLabel` | due and catalog group labels, three labels on the client card, "PROPONOWANE", "NASTĘPNA" |
| `EmptyMessage` | the empty states of Dziś, Klienci and Terminy |
| `StatusTag` | the box of `DueStatusTag`, `BookingTag` and Dziś's "zrobione" / "nie było" |
| `NextDueBox`, `LabelValueRow` | the next-due boxes of the client form and visit sheet, the date rows of the client card |
| `showAppSheet` | the five identical `showModalBottomSheet` calls |
| `ChipStrip` | the Dziś day strip (PR 2) and the booking day picker (PR 4) |

Lifted after the screen PRs, once the splits had left the copies side by side:

| Widget | Replaces |
|---|---|
| `AppSheetBody`, `KeyboardInset` | the scrolling column of the five sheets, the keyboard padding of three |
| `BackAppBar` | the app bar of the client card, client form and catalogue |
| `NextDueRow`, `PriceField` | the next-due row of the client form and visit sheet, the price fields of the visit and service type sheets |
| `FieldLabel` | the label of `LabeledField` and of the two chip groups |
| `BottomHairline` | the rows of Terminy, the catalogue and Dziś |

### PR 2 – Dziś (`pages/today/`)

Target: `today_page.dart` under 120 lines; no file in `widgets/` over 150.

- `today_page.dart`: `TodayPage`; `TodayView` with the `AppLifecycleListener`,
  `handleSignal` and a `Scaffold` whose app bar is `Text(l10n.todayTitle)` and
  whose body is `const TodayBody()`. Nothing else.
- `widgets/today_body.dart`: `TodayBody`, a stateful leaf that owns the
  Dzień / Tydzień `_view` (it stays view chrome; the tests tap "Tydzień"
  against a mock cubit, so it cannot move into the cubit). Selects
  `(isLoading, hasDays)` and shows the spinner, `TodayEmpty(loadFailed)`,
  `TodayDayView` or `TodayWeekView`. Builds the `TodayViewToggle` once and
  passes it down as a child, so a day change never rebuilds it.
- `widgets/today_view_toggle.dart`: `TodayViewToggle` and the `TodayViewMode`
  enum; no cubit.
- `widgets/today_day_view.dart`: `TodayDayView` selects
  `days.elementAtOrNull(selected)` (Equatable: fires only when the shown day
  changes). Renders `ReorderableListView.builder` over `day.stops`
  (a long press drags, through `ReorderableDelayedDragStartListener` on each
  row and on the next-stop card's text only; `onReorderItem` through
  `context.read`), with `header: _DayHeader` (subtitle, the toggle child,
  `const TodayStrip()`, `const TodayOverdueBanner()`, the all-done line) and
  the footer (empty state or "Ułóż trasę"). It binds the rows' callbacks
  (open the client card with `openClientCard`, "Nie było klienta"): a dragged
  row is drawn in the Navigator's overlay, above the `BlocProvider`, so a row
  that read the cubit from its own context would throw there.
- `widgets/today_strip.dart`: `TodayStrip` selects `days.length` and renders
  the package's `ChipStrip`, its `prototypeLabel` being the chip's label with
  blank texts; each item is `_StripChip(index)` selecting
  `(days.elementAtOrNull(index), index == selected)` and rendering
  `SizedBox.shrink()` for a null day. The regression checks are the "each day
  is at least a 48 dp target" test and the 200 %-text test ("A full week on a
  360 × 640 screen") in `today_page_test.dart`.
- `widgets/today_overdue_banner.dart`: selects `overdueUnbooked`;
  `SizedBox.shrink()` at zero.
- `widgets/today_next_stop_card.dart`, `widgets/today_stop_row.dart`: take a
  `TodayStopViewModel` and callbacks, and never read the cubit.
- `widgets/today_week_view.dart`: `TodayWeekView` selects `days.length` and
  renders `ListView.builder` (the toggle child first), each
  `_WeekCard(index)` selecting `days.elementAtOrNull(index)` (null renders
  nothing); a tap calls `selectDay(index)`
  through `context.read` and the body's `onSelect` switches to Dzień.
- `widgets/today_empty.dart`: text plus "Otwórz terminy"; no cubit.

### PR 3 – Forms that emit per keystroke (`pages/clients/client_form_page.dart`, `pages/sign_in/`)

- `client_form_page.dart`: `ClientFormPage`; `ClientFormView` with
  `handleSignal` and a `Scaffold` whose body is `const ClientFormBody()`.
- `widgets/client_form_body.dart`: selects `(isLoading, fieldsVersion,
  isEditing)`; the spinner, or a `ListView` keyed `ValueKey(fieldsVersion)`
  (the key must keep wrapping every field: a picked contact resets them) of
  const field widgets, the pick-contact button, the equipment list, the note
  field and `const ClientFormSaveButton()`.
- `widgets/client_form_fields.dart`: one widget per text field. A field
  selects only its own error (`error == ClientValidationError.nameEmpty`),
  reads its initial value once with `context.read` (the `TextFormField`
  reads `initialValue` once; the version key is what resets it) and sends
  `onChanged` through `context.read`.
- `widgets/client_form_equipment.dart`: `ClientFormEquipmentList` selects
  `(equipment, canAddEquipment)`; each `ClientFormEquipmentCard(row)` selects
  `serviceTypes` and computes the row's chips in the renderer; the
  remove-with-undo snackbar stays in the card; `_NextDueBox(row)` is a
  parameter widget.
- `widgets/client_form_save_button.dart`: selects `canSave`.
- `sign_in_page.dart`: `SignInPage`; `SignInView` with `handleSignal`, a
  `PopScope` selecting `(step, isBusy)` and a `Scaffold` whose body is the
  `AutofillGroup` over `KeyedSubtree(key: ValueKey(step), child: const
  SignInStepForm())`. The key keeps wrapping every field.
- `widgets/sign_in_step_form.dart`: selects `(step, email)` for the title,
  lead and which fields show; lays out the field widgets and the links.
- `widgets/sign_in_fields.dart`: e-mail field selects `emailError`, code
  field `codeError`, password field nothing (its step facts come as
  parameters); `SignInSubmitButton` selects `(canSubmit, isBusy)` and takes
  the label; the links select `isBusy`.

### PR 4 – Sheets (`pages/visits/`, `pages/booking/`, `pages/catalog/service_type_sheet.dart`)

- `visit_sheet.dart`: `VisitSheet.show` and the provider; `VisitSheetView`
  with `handleSignal`, the keyboard inset padding and a body selecting
  `isLoading` → spinner or `const VisitForm()`.
- `widgets/visit_form.dart`: the `SingleChildScrollView` (a form under the
  keyboard, the one allowed use) of const children.
- `widgets/visit_work_chips.dart`: selects `(equipment, ticked)`.
- `widgets/visit_form_fields.dart`: date selects `dateError`, price
  `isPriceInvalid`, note nothing; `VisitNextDue` selects `nextDueLabel`;
  `VisitFormButtons` selects `(canSave, isEditing, isSaving)`.
- `booking_sheet.dart`: `BookingSheet.show`, the provider, `BookingSheetView`
  with `handleSignal` and a body selecting `isLoading`.
  `BookingCubit` constructs a new `BookingState` with new `days`, `slots` and
  `proposals` lists on every emission, so the three list widgets select per
  item, as the Dziś strip does, and a chip tap rebuilds only the chips whose
  item or selection changed.
- `widgets/booking_proposals.dart`: selects `proposals.length`; each chip
  selects `proposals.elementAtOrNull(index)`.
- `widgets/booking_day_picker.dart`: the arrows select `canGoBack`; the
  chips become the package's `ChipStrip` (blank-text `prototypeLabel`), the count from `days.length` and
  each chip selecting `(days.elementAtOrNull(index), index == selectedDay)`.
- `widgets/booking_slots.dart`: selects `slots.length`; each chip selects
  `(slots.elementAtOrNull(index), slots.elementAtOrNull(index) ==
  selectedSlot)`.
- `widgets/booking_footer.dart`: the fixed-time switch selects `isTimeFixed`;
  the book and cancel buttons select `(canBook, selectedSlot, hasBooking,
  isSaving)`.
- `service_type_sheet.dart`: the `context.watch` becomes per-field selectors
  in `widgets/service_type_form_fields.dart`; same shape as the visit form.

### PR 5 – The client card and the client list (`pages/clients/`)

- `client_detail_page.dart`: `ClientDetailPage`; `ClientDetailView` with
  `handleSignal` and a `Scaffold`: `const BackLink()` title, an edit action
  selecting `client?.id`, body `const ClientCard()`, bottom bar selecting
  `client?.id` for "Zapisz wizytę".
- `widgets/client_card.dart`: selects `client` (Equatable); the spinner or a
  `CustomScrollView`: `SliverToBoxAdapter`s for the header, the action
  buttons, the tags, the note, and `SliverList.builder`s for the equipment
  cards and the visit history (the history grows with the years).
- `widgets/client_equipment_card.dart` (with `_DateRow`),
  `widgets/client_visit_card.dart` (keeps the open-and-undo logic): parameter
  widgets.
- `clients_page.dart`: `ClientsPage`; `ClientsView` with `_addClient` and a
  `Scaffold` whose app-bar count is `const ClientsCount()` selecting
  `(isLoading, items.length)` and whose body is `const ClientsBody()`.
- `widgets/clients_body.dart`: selects `(isLoading, isEmpty)`; the add
  button, `const ClientsSearchField()` (no selection; `onChanged` through
  `context.read`, so a keystroke no longer rebuilds the field) and
  `const ClientsList()`.
- `widgets/clients_list.dart`: selects `(items, query)` and filters in the
  renderer; `ListView.separated` as today, rows keyed `ValueKey(id)`.

### PR 6 – Terminy, Usługi i cykle, Przywracanie (`pages/due/`, `pages/catalog/catalog_page.dart`, `pages/restore/`)

- `due_page.dart`: `DuePage`; `DueView` with `_openClient` and a `Scaffold`
  whose body is `const DueBody()`.
- `widgets/due_body.dart`: a `BlocBuilder` is right here (the body renders
  the whole state); a `CustomScrollView` with the count, a section label and
  a `SliverList.builder` per group. `widgets/due_row.dart` is a
  parameter widget; the section labels are the package's `SectionLabel`.
- `catalog_page.dart`: `CatalogPage`; `CatalogView` with `handleSignal`,
  `_addTrade` and a `Scaffold` whose body is `const CatalogBody()`.
- `widgets/catalog_body.dart`: a `BlocBuilder` (the body renders the whole
  state, and `CatalogCubit` builds `trades` fresh per emit); the
  `ListView(children:)` may stay, as a catalogue is a fixed handful of rows;
  a `CustomScrollView` with a `SliverMainAxisGroup` per trade is the
  optional upgrade. `widgets/service_type_row.dart` and
  `widgets/trade_sheet.dart` (the stateful "Nowa branża" sheet) move out.
- `restore_page.dart`: the `context.watch` becomes selectors on the sealed
  state's facts (a record out of the pattern match), the rest unchanged.

### PR 7 – The guard

Last, so CI never goes red while the pages are still being moved:
`tool/check_layering.sh` gains a "widget hygiene" section (it already runs
in CI and at the end of every Claude Code turn through the hook, so a new
script would buy nothing): over `apps/mobile/lib/pages` and
`apps/mobile/lib/common`, fail on a Dart file over 300 lines, on
`context.watch<`, and on `Widget _build`. `SingleChildScrollView` is not
grepped: the sheets use it legitimately. The melos script description and
the CI job name stay.

## Skills to load

The global `flutter-*` skills to load per PR: `flutter-widget-performance` (every PR: the rebuild
decision table, lists, the `TextPainter` pre-measure recipe if a strip height
needs it), `flutter-state-management` (the side channels and the
`context.select` shapes), `flutter-testing` (the page tests and `pumpApp`),
`flutter-clean-architecture` (where a widget two pages share goes). Where a
skill and `CLAUDE.md` disagree, `CLAUDE.md` wins.

## Beyond the pages

The refactor also covers the files over 500 lines outside `pages/`.
Measured 2026-12-08, two qualify; each gets its own PR from `main`, a
mechanical split with no signature, query or behaviour change:

- `packages/rewizyta_repositories/lib/src/sync/sync_repository_impl.dart`
  (589 lines).
- `apps/website/lib/waitlist/signup_form.dart` (643 lines), checked with a
  Dart 3.13 SDK.

`sync_service_impl.dart` (404 lines) and the large test files stay as they are.

## Verification

Per PR, in this order:

```bash
melos run analyze
melos run layering
cd apps/mobile && flutter test test/pages
melos run e2e   # with an emulator up; the flows of the touched screens
```

Spot check once per PR with DevTools, "Track widget builds", on a debug
build: a Dziś chip tap rebuilds that chip and the day list only; a keystroke
in a client form field rebuilds that field and the save button only; typing
in the clients search rebuilds the list, not the field. The
`AppBlocObserver` transition log shows no emission the UI did not need.

## Acceptance criteria

- No page file over 300 lines; no `widgets/` file over 150.
- No `context.watch` and no `BlocBuilder` around a `Scaffold` or a whole form
  under `apps/mobile/lib/pages`.
- Every page test in `apps/mobile/test/pages` passes without edits; every
  Maestro flow passes.
- No new string in `app_pl.arb`, no cubit signature changed, no new
  third-party dependency.
- `apps/mobile/lib/common/widgets/` is gone; the widgets of the table above
  exist once, in `rewizyta_widgets`, and `melos run layering` proves the
  package imports nothing above `view_models`.

## Out of scope

- The cubits and states. They are Equatable, emit deduplicated states and
  are under 280 lines each; `TodayCubit._emitState` building `days` fresh
  is correct and the selectors work around it.
- `app/dependency/dependencies.dart` (285 lines) and the package's
  `app_theme.dart` (about 270): registration and theme tables, not widget
  trees; the guard covers neither.
- Golden tests, rebuild-count tests, `RepaintBoundary`s: nothing animates
  and nothing was measured slow. Add when DevTools shows a reason.
- A `widgets/` barrel per feature (Catalyst has one): a page imports its
  three or four widgets by path.
- A separate `rewizyta_theme` package and a `rewizyta_assets` package: the
  theme lives in `rewizyta_widgets` and the fonts stay in the app until a
  second consumer of either appears.

## Risks

- The strips' `prototypeLabel` must have the same widgets as the real label,
  or the strip is the wrong height; the large-text tests are the check.
- `ValueKey(fieldsVersion)` and `ValueKey(step)` must stay above every field
  they reset; a field moved outside the keyed subtree keeps stale text.
- `ReorderableListView.builder` with `header` and `footer` is a straight
  swap for the `children:` form; the stops keep `ValueKey(appointmentId)`.
- Tests that stub `cubit.state` with `thenReturn` and never emit: selectors
  read `cubit.state` at build, so they render the stub as the builders do;
  tests that emit through `whenListen` (`client_form_page_test`,
  `sign_in_page_test`) drive the selectors as they drive the builders. A test
  that re-stubs `state` after pumping and re-pumps without an emission would
  see a const child keep its old value; none was found on 2026-12-08, but
  check the touched test file for that pattern in every PR.
