import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final now = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 4);
  final l10n = lookupAppLocalizations(const Locale('pl'));
  final client = Client(
    id: 'c1',
    name: 'Jan',
    phone: '+48601234567',
    town: 'Nysa',
    createdAt: now,
    updatedAt: now,
  );
  final chimney = ServiceType(
    id: 's1',
    cycleMonths: 12,
    template: ServiceTypeTemplate.chimneyInspection,
    createdAt: now,
    updatedAt: now,
  );
  final boiler = ServiceType(
    id: 's2',
    cycleMonths: 12,
    name: 'Kocioł',
    createdAt: now,
    updatedAt: now,
  );

  Equipment equipment(String id, String serviceTypeId, DateTime? nextDueAt) => Equipment(
    id: id,
    clientId: 'c1',
    serviceTypeId: serviceTypeId,
    nextDueAt: nextDueAt,
    createdAt: now,
    updatedAt: now,
  );

  DueListItemViewModel? build(List<Equipment> items) => DueListItemViewModel.fromDomain(
    client,
    equipment: items,
    serviceTypes: [chimney, boiler],
    today: today,
  );

  test('takes the earliest status and names only the due services', () {
    final vm = build([
      equipment('e1', 's1', DateTime.utc(2026, 10, 30)),
      equipment('e2', 's2', DateTime.utc(2027, 6)),
    ])!;

    expect(vm.status, const DueStatusViewModel(kind: DueStatusKind.overdue, count: 5));
    expect(vm.phone, '+48601234567');
    expect(vm.subtitle(l10n), 'Nysa · Przegląd przewodów kominowych');
  });

  test('names each due service type once', () {
    final vm = build([
      equipment('e1', 's1', DateTime.utc(2026, 11, 4)),
      equipment('e2', 's1', DateTime.utc(2026, 12)),
      equipment('e3', 's2', DateTime.utc(2027, 1, 3)),
    ])!;

    expect(vm.status.kind, DueStatusKind.today);
    expect(vm.subtitle(l10n), 'Nysa · Przegląd przewodów kominowych, Kocioł');
  });

  test('carries the booking time through and compares by it', () {
    final at = DateTime.utc(2026, 11, 5, 8);
    final items = [equipment('e1', 's1', DateTime.utc(2026, 10, 30))];
    final booked = DueListItemViewModel.fromDomain(
      client,
      equipment: items,
      serviceTypes: [chimney],
      today: today,
      bookingAt: at,
    )!;

    expect(booked.bookingAt, at);
    expect(build(items)!.bookingAt, isNull);
    expect(booked, isNot(build(items)));
  });

  test('is null when nothing is due within 60 days', () {
    expect(build([]), isNull);
    expect(build([equipment('e1', 's1', null)]), isNull);
    expect(build([equipment('e1', 's1', DateTime.utc(2027, 1, 4))]), isNull);
  });

  group('listFrom', () {
    final other = Client(id: 'c2', name: 'Ewa', createdAt: now, updatedAt: now);
    final booking = Appointment(
      id: 'a1',
      clientId: 'c1',
      startsAt: DateTime.utc(2026, 11, 5, 8),
      createdAt: now,
      updatedAt: now,
    );

    test('keeps the due clients in order, each with its own equipment and booking', () {
      final items = DueListItemViewModel.listFrom(
        [client, other],
        equipment: [
          equipment('e1', 's1', DateTime.utc(2026, 10, 30)),
          Equipment(
            id: 'e2',
            clientId: 'c2',
            serviceTypeId: 's2',
            nextDueAt: DateTime.utc(2026, 11, 20),
            createdAt: now,
            updatedAt: now,
          ),
        ],
        serviceTypes: [chimney, boiler],
        bookings: {'c1': booking},
        today: today,
      );

      expect(items.map((item) => item.id), ['c1', 'c2']);
      expect(items.first.bookingAt, booking.startsAt);
      expect(items.first.status.kind, DueStatusKind.overdue);
      expect(items.last.bookingAt, isNull);
      expect(items.last.subtitle(l10n), 'Kocioł');
    });

    test('drops clients with nothing due', () {
      final items = DueListItemViewModel.listFrom(
        [client, other],
        equipment: [equipment('e1', 's1', DateTime.utc(2027, 6))],
        serviceTypes: [chimney],
        bookings: const {},
        today: today,
      );

      expect(items, isEmpty);
    });
  });

  group('SMS status', () {
    final items = [equipment('e1', 's1', DateTime.utc(2026, 10, 30))];

    Reminder reminder({
      String clientId = 'c1',
      ReminderKind kind = ReminderKind.due,
      ReminderStatus status = ReminderStatus.sent,
      DateTime? dueOn,
      int sentOn = 1,
    }) => Reminder(
      id: '$clientId$kind$status$sentOn',
      clientId: clientId,
      kind: kind,
      status: status,
      dueOn: dueOn ?? DateTime.utc(2026, 10, 30),
      sendAt: DateTime.utc(2026, 10, sentOn),
      phone: '+48601234567',
      body: 'Test',
      createdAt: now,
      updatedAt: now,
    );

    SmsStatus? statusOf(List<Reminder> reminders, {DateTime? bookingAt}) =>
        DueListItemViewModel.fromDomain(
          client,
          equipment: items,
          serviceTypes: [chimney],
          today: today,
          bookingAt: bookingAt,
          reminders: reminders,
        )!.smsStatus;

    test('S167: maps every reminder status', () {
      expect(ReminderStatus.values.map(SmsStatus.fromDomain), [
        SmsStatus.waiting,
        SmsStatus.sent,
        SmsStatus.delivered,
        SmsStatus.failed,
        null,
      ]);
    });

    test('S167: ignores another kind, a cancelled one, an old date and another client', () {
      expect(
        statusOf([
          reminder(kind: ReminderKind.manual),
          reminder(kind: ReminderKind.appointment),
          reminder(status: ReminderStatus.cancelled),
          reminder(dueOn: DateTime.utc(2025, 10, 30)),
          reminder(clientId: 'c2'),
        ]),
        isNull,
      );
    });

    test('S167: of two offsets the later one wins, in any order', () {
      final early = reminder(status: ReminderStatus.delivered);
      final late = reminder(status: ReminderStatus.pending, sentOn: 20);

      expect(statusOf([early, late]), SmsStatus.waiting);
      expect(statusOf([late, early]), SmsStatus.waiting);
    });

    test('S167: a later cancelled one does not hide the one sent before it', () {
      final sent = reminder();
      final cancelled = reminder(status: ReminderStatus.cancelled, sentOn: 20);

      expect(statusOf([sent, cancelled]), SmsStatus.sent);
    });

    test('S167: a local date matches the UTC date of the same day', () {
      expect(statusOf([reminder(dueOn: DateTime(2026, 10, 30))]), SmsStatus.sent);
    });

    test('S168: a booking hides it', () {
      expect(statusOf([reminder()], bookingAt: DateTime.utc(2026, 11, 5, 8)), isNull);
    });

    test('S169: an overdue client keeps the status of the reminder for that date', () {
      final vm = DueListItemViewModel.listFrom(
        [client],
        equipment: items,
        serviceTypes: [chimney],
        bookings: const {},
        today: today,
        reminders: [reminder(status: ReminderStatus.failed)],
      ).single;

      expect(vm.status.kind, DueStatusKind.overdue);
      expect(vm.smsStatus, SmsStatus.failed);
    });

    test('S174: without reminders, as on Dziś, the rows are as before', () {
      final rows = DueListItemViewModel.listFrom(
        [client],
        equipment: items,
        serviceTypes: [chimney],
        bookings: const {},
        today: today,
      );

      expect(rows, [build(items)]);
      expect(rows.single.smsStatus, isNull);
    });
  });

  test('the subtitle drops what is unknown', () {
    const bare = DueListItemViewModel(
      id: 'c1',
      name: 'Jan',
      status: DueStatusViewModel(kind: DueStatusKind.today),
    );
    expect(bare.subtitle(l10n), isNull);
  });
}
