---
title: "feat(app): show bookings on the due list and book from the row"
type: feat
date: 2026-11-24
---

## feat(app): show bookings on the due list and book from the row - Standard

## Overview

M4 item in `docs/IMPLEMENTATION_PLAN.md:63`. A Terminy row whose client has an
open booking shows the green "umówiony pn 29.09, 09:30" tag next to its status
tag, as the client card already does. Each row gets an "Umów termin" button
("Zmień termin" once booked) that opens the existing `BookingSheet` without
leaving Terminy.

## Problem Statement / Motivation

The due list is "the core promise: nobody gets lost" (`docs/APP_FLOW.md:61`).
At the moment a technician can't tell from the list which overdue clients
already have a visit booked. They have to open each card. `DESIGN_BRIEF.md:51-52`
asks Terminy to show "booked or not" without a tap. Journey 3
(`APP_FLOW.md:115-116`) has the technician call from the row and then book.
Today that booking takes a detour through the card.

## Proposed Solution

One stream added top to bottom, following the existing patterns:

1. **Repository.** `AppointmentsRepository.watchPlanned()` returns the live
   (`deleted_at IS NULL`) `planned` appointments, earliest first. It has no date
   bound: the service filters on every emission, and a bound fixed at subscribe
   time would go stale at midnight. Only `watchByClient` (one client) and
   `watchBetween` (needs an upper bound) exist today.
2. **Service.** `AppointmentsService.watchOpenBookings()` returns
   `Stream<Map<String, Appointment>>`: for each client id, that client's open
   booking. It groups the planned rows by `clientId` and calls the existing
   `_openBooking(group)` on each group. That is the same code as
   `watchOpenBooking(clientId)`: the earliest planned, non-deleted appointment
   from local midnight today on, recomputed with `_now()` on each emission.
   Groups that come out null are left out of the map.
3. **Cubit.** `DueCubit` takes `AppointmentsService` as a fourth constructor
   argument and subscribes `#bookings`. `_emitItems` waits for all four streams,
   so a row never shows without its tag, and passes
   `bookingAt: bookings[client.id]?.startsAt`.
4. **View model.** `DueListItemViewModel` gains `DateTime? bookingAt`, which
   `fromDomain(…, DateTime? bookingAt)` copies through. It only needs the time,
   so it takes the time, not the `Appointment`. Add it to `props`.
5. **Shared widget.** Move `_BookingTag` out of
   `client_detail_page.dart:205-226` into
   `apps/mobile/lib/common/widgets/booking_tag.dart` as `BookingTag`, next to
   `due_status_tag.dart`. The card and the row both use it.
6. **Row.** `_DueRow` (`due_page.dart:113`) puts its tags in a `Wrap`, as the
   card does (`client_detail_page.dart:145-154`):
   - `DueStatusTag`.
   - `BookingTag` when `bookingAt != null`.
   - A small `TextButton`, "Umów termin" or "Zmień termin" (the existing
     `bookingOpen` / `bookingChange` strings), calling
     `BookingSheet.show(context, clientId: item.id)`.

   The button is shown even without a phone. The "Dzwoń" trailing button and the
   row tap (the card) stay as they are.

```dart
// packages/rewizyta_services/lib/src/appointment/appointments_service_impl.dart
@override
Stream<Map<String, Appointment>> watchOpenBookings() =>
    _appointments.watchPlanned().map((planned) {
      final byClient = <String, List<Appointment>>{};
      for (final appointment in planned) {
        (byClient[appointment.clientId] ??= []).add(appointment);
      }
      return {
        for (final MapEntry(:key, :value) in byClient.entries)
          if (_openBooking(value) case final booking?) key: booking,
      };
    });
```

```dart
// apps/mobile/lib/pages/due/due_page.dart, inside _DueRow's subtitle
Wrap(
  spacing: AppSpacing.sm,
  runSpacing: AppSpacing.xs,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: [
    DueStatusTag(status: item.status),
    if (item.bookingAt != null) BookingTag(startsAt: item.bookingAt!),
    TextButton(
      onPressed: () => BookingSheet.show(context, clientId: item.id),
      child: Text(item.bookingAt == null ? l10n.bookingOpen : l10n.bookingChange),
    ),
  ],
),
```

### Decisions recorded

- **Row action.** A button next to the tags, not an automatic sheet on return
  from the dialer (decided 2026-11-24). The dialer approach would have left
  clients with no phone unbookable from the row. It would also have opened the
  sheet on any return to the app, because the app can't tell whether a call
  happened, and Maestro couldn't test it. The V1 call screen
  (`APP_FLOW.md:99`) is where "after the call" belongs.
- **Booked clients stay on the list, in the same order, and count in "{n}
  klientów do obsłużenia".** They are still due until the visit is recorded.
  Saving the visit moves their date, so they drop off the list. Dziś's "bez
  umówionej wizyty" banner will count separately when it lands.
- **Earliest booking wins** when sync leaves a client with two open bookings,
  as on the card.
- **A booking earlier today that has passed still shows**, because the visit may
  not be recorded yet. A planned appointment from an earlier day doesn't show.
  The no-show control on Dziś will clean those up. (Withdrawn 2026-11-30:
  Dziś shows no past days, so those bookings stay planned; see the today-screen
  plan, "Past bookings stay stale".)

## Technical Considerations

- **Layering.** The cubit injects only services. The repository change stays in
  `rewizyta_repositories`, and DI changes only in `dependencies.dart:173`.
  `melos run layering` checks this.
- **Offline.** The data comes from a drift stream only, with no network call.
- **Performance.** One more stream on Terminy. The `planned` filter keeps it to
  the open bookings plus the past ones never recorded or marked, tens for one
  technician. If that ever grows, add a lower bound on `starts_at`; the
  no-show control on Dziś keeps it small.
- **Midnight rollover.** This is an existing limit, not new. `today` and
  local midnight are recomputed only when a stream emits (`due_cubit.dart:55`,
  `appointments_service_impl.dart:72-74`). After midnight, yesterday's unrecorded
  booking keeps its tag until the next write or the next time the page is
  built. Name it in a plain comment on `watchOpenBookings`; fix it for every
  screen with the Dziś day-change tick if it ever matters.
- **The tag has no year.** It shows the same `pn 29.09, 09:30` format as the
  card. Bookings are at most a week ahead, so this is unambiguous.
- **Accessibility.** The row button is a real `TextButton` with a 48 dp
  target, and the `Wrap` moves it onto the next line at large font sizes. The
  tag text is in the row's merged semantics, which is what Maestro reads. The
  button must stay its own semantics node, so that TalkBack and Maestro can
  select it.
- **Strings.** No new strings. Update the `@bookingOpen`, `@bookingChange` and
  `@bookingTag` descriptions in `app_pl.arb` to mention the due list row.

## Success Criteria

```success-criteria
GOAL: A Terminy row shows the client's open booking as the shared "umówiony …" tag, and its "Umów termin" / "Zmień termin" button opens the booking sheet, whose result updates the row without leaving Terminy.

SUCCESS CRITERIA:
- AppointmentsRepository.watchPlanned returns only live, planned appointments, earliest first; repository tests on NativeDatabase.memory() cover cancelled, done, no_show and soft-deleted rows | verify: cd packages/rewizyta_repositories && dart test test/appointments_repository_impl_test.dart
- AppointmentsService.watchOpenBookings maps each client to its open booking: a booking yesterday is absent, one earlier today is present, two open bookings yield the earliest | verify: cd packages/rewizyta_services && dart test test/appointments_service_impl_test.dart
- DueCubit emits rows with bookingAt from the bookings stream, waits for all four streams before the first emit, and routes a bookings-stream error through emitError | verify: cd packages/rewizyta_blocs && flutter test test/due_cubit_test.dart
- DueListItemViewModel.fromDomain carries bookingAt through and includes it in props | verify: cd packages/rewizyta_view_models && flutter test test/due_list_item_view_model_test.dart
- A due row shows "umówiony …" and "Zmień termin" for a booked item, "Umów termin" and no tag otherwise, the button also on a row without a phone, and tapping it opens BookingSheetView (MockBookingCubit registered as in client_detail_page_test.dart) | verify: cd apps/mobile && flutter test test/pages/due/due_page_test.dart
- The client card still shows the booking tag through the shared BookingTag widget | verify: cd apps/mobile && flutter test test/pages/clients/client_detail_page_test.dart && ! grep -q "_BookingTag" lib/pages/clients/client_detail_page.dart
- The whole workspace analyzes clean, keeps the layering and passes every test | verify: melos run analyze && melos run layering && melos run test
- Journey 3 runs end to end on the emulator: add a client with an overdue last visit, open Terminy, tap "Umów termin" on the row, book tomorrow's first hour, see "umówiony" on the row and "Zmień termin" | verify: manual 1. Start an Android emulator. 2. Run `maestro test apps/mobile/.maestro/due_booking.yaml`. 3. The flow passes.
- Docs match the code: IMPLEMENTATION_PLAN.md:63 ticked with a dated note, APP_FLOW.md:87 no longer says "Opened from Klient so far", the Terminy row in APP_FLOW.md:82 names the row button | verify: grep -q "\[x\] Due list rows show" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Opened from Klient so far" docs/APP_FLOW.md && grep '^| Terminy | `/due` | Tab' docs/APP_FLOW.md | grep -q "Zmień termin"

NON-GOALS:
- Opening the sheet automatically after "Dzwoń" (V1 call screen).
- Re-sorting booked rows or changing the "{n} klientów do obsłużenia" count.
- The SMS status on the row (M6), the Dziś "bez umówionej wizyty" banner (M4 Today).
- Fixing midnight rollover for the due list or the card.
- Cleaning up past planned appointments (no-show control, M4 Today).

VERIFICATION COMMAND: ! grep -q "_BookingTag" apps/mobile/lib/pages/clients/client_detail_page.dart && melos run analyze && melos run layering && melos run test && grep -q "\[x\] Due list rows show" docs/IMPLEMENTATION_PLAN.md && ! grep -q "Opened from Klient so far" docs/APP_FLOW.md && grep '^| Terminy | `/due` | Tab' docs/APP_FLOW.md | grep -q "Zmień termin"
```

## Tasks

- [x] `packages/rewizyta_repositories/lib/src/appointment/appointments_repository.dart`, `appointments_repository_impl.dart`: `watchPlanned()`.
- [x] `packages/rewizyta_repositories/test/appointments_repository_impl_test.dart`: status, soft delete, order.
- [x] `packages/rewizyta_services/lib/src/appointment/appointments_service.dart`, `appointments_service_impl.dart`: `watchOpenBookings()` grouping by client through the existing `_openBooking`, midnight comment.
- [x] `packages/rewizyta_services/test/appointments_service_impl_test.dart`: yesterday / earlier today / two open / per-client map.
- [x] `packages/rewizyta_view_models/lib/src/due/due_list_item_view_model.dart` (+ test): `bookingAt` field and `fromDomain` parameter, `props`.
- [x] `packages/rewizyta_blocs/lib/src/due/due_cubit.dart` (+ `test/due_cubit_test.dart`): fourth service, `#bookings` subscription, wait-for-all, error path; a `broadcast()` controller for the new stream.
- [x] `apps/mobile/lib/app/dependency/dependencies.dart:173`: pass `get<AppointmentsService>()`.
- [x] `apps/mobile/lib/common/widgets/booking_tag.dart`: `BookingTag`, moved from `client_detail_page.dart`; the card imports it.
- [x] `apps/mobile/lib/pages/due/due_page.dart`: tags `Wrap`, booking tag, "Umów termin" / "Zmień termin" button.
- [x] `apps/mobile/test/pages/due/due_page_test.dart`: booked / unbooked / no-phone rows, button opens `BookingSheetView` (`_TestDependencies` + `MockBookingCubit`, as in `client_detail_page_test.dart:23-29`). The "tap doesn't open the card" case uses the `GoRouter` harness at `due_page_test.dart:105-125` with a stub `/clients/:id` page and asserts that the stub never appears.
- [x] `apps/mobile/.maestro/due_booking.yaml`: journey 3 from Terminy (skip "Dzwoń"; the emulator has no call to return from). Add the client with "Ostatnia wizyta" `14.10.2025` typed as in `clients.yaml:36-38`. The first service type has a 12-month cycle, so the client is due 14.10.2026 and overdue on any later run date. Open Terminy, `tapOn: "Umów termin"`, book tomorrow's first hour as `booking.yaml` does, then assert `"(?s).*umówiony.*"` and "Zmień termin" on the row. If the `ListTile`'s merged semantics swallow the button, wrap the button in its own `Semantics(button: true)` boundary so Maestro can still select it.
- [x] `packages/rewizyta_localization/lib/l10n/app_pl.arb`: descriptions of `bookingOpen`, `bookingChange`, `bookingTag` name the due list row too, so translators see every place they appear.
- [x] `docs/IMPLEMENTATION_PLAN.md:63` tick with a dated note; `docs/APP_FLOW.md:87` "Opened from Klient and Terminy"; `docs/APP_FLOW.md:82` adds the row's "Umów termin" / "Zmień termin" button.

## Success Metrics

The technician can see who is booked without opening a card, and can book
from Terminy in three taps: "Umów termin", a slot, "Umów na …".

## Dependencies & Risks

- Depends only on merged work: `BookingSheet` and `AppointmentsService` (#26).
- **Risk: the row button inside a `ListTile` subtitle.** A tap on the button
  must not also open the card. A nested `TextButton` wins the gesture arena.
  The widget test checks this through the `GoRouter` harness, so the stub card
  page must never appear.
- **Risk: Maestro selector clash.** With several due rows, "Umów termin"
  matches each row. The flow uses one client, so there is a single match.

## References & Research

- Client-card booking tag and layout: `apps/mobile/lib/pages/clients/client_detail_page.dart:138-154`, `:205-226`
- Open-booking rule: `packages/rewizyta_services/lib/src/appointment/appointments_service_impl.dart:21-22`, `:71-83`
- Due cubit stream combining: `packages/rewizyta_blocs/lib/src/due/due_cubit.dart:25-38`, `:50-74`
- Sheet on the root navigator: `apps/mobile/lib/pages/booking/booking_sheet.dart:14-25`
- Booking flow to copy: `apps/mobile/.maestro/booking.yaml`
- Spec: `docs/APP_FLOW.md:82`, `:87`, `:115-116`; `docs/PRD.md:60`, `:103`; `docs/DESIGN_BRIEF.md:51-52`, `:91`
- Related PR: #26 (booking from the client card)
