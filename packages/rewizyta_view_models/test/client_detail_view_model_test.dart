import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final now = DateTime.utc(2026);

  test('formats the phone and the address', () {
    final vm = ClientDetailViewModel.fromDomain(
      Client(
        id: '1',
        name: 'Jan',
        phone: '+48601234567',
        addressLine: 'ul. Leśna 12',
        town: 'Nowy Targ',
        note: 'Pies',
        createdAt: now,
        updatedAt: now,
      ),
      today: now,
    );

    expect(vm.phone, '+48601234567');
    expect(vm.phoneLabel, '601 234 567');
    expect(vm.addressLabel, 'ul. Leśna 12, Nowy Targ');
    expect(vm.note, 'Pies');
  });

  test('S466: carries whether automatic reminders are on', () {
    final client = Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now);

    expect(ClientDetailViewModel.fromDomain(client, today: now).remindersEnabled, isTrue);
    expect(
      ClientDetailViewModel.fromDomain(
        client.copyWith(remindersEnabled: false),
        today: now,
      ).remindersEnabled,
      isFalse,
    );
  });

  test('carries when the open booking starts', () {
    final booking = Appointment(
      id: 'a',
      clientId: '1',
      startsAt: DateTime.utc(2026, 11, 13, 8),
      createdAt: now,
      updatedAt: now,
    );
    final client = Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now);

    expect(
      ClientDetailViewModel.fromDomain(client, booking: booking, today: now).bookingAt,
      DateTime.utc(2026, 11, 13, 8),
    );
    expect(ClientDetailViewModel.fromDomain(client, today: now).bookingAt, isNull);
  });

  test('fills the SMS from the profile and the live equipment, deleted rows left out', () {
    final komin = ServiceType(
      id: 's',
      name: 'Komin',
      cycleMonths: 12,
      createdAt: now,
      updatedAt: now,
    );
    final vm = ClientDetailViewModel.fromDomain(
      Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now),
      profile: Profile(
        userId: 'u1',
        smsTemplate: 'Dzień dobry {imie}, {usluga} – {termin}',
        reminderOffsetsDays: const [7],
        smsBalance: 0,
        timezone: 'Europe/Warsaw',
        workStart: '08:00:00',
        workEnd: '16:00:00',
        slotsPerDay: 8,
        slotMinutes: 60,
        travelSpeedKmh: 40,
        routeMode: RouteMode.nearestNeighbour,
        createdAt: now,
        updatedAt: now,
      ),
      serviceTypes: [komin],
      equipment: [
        Equipment(
          id: 'deleted',
          clientId: '1',
          serviceTypeId: 's',
          nextDueAt: DateTime.utc(2026, 3),
          createdAt: now,
          updatedAt: now,
          deletedAt: now,
        ),
        Equipment(
          id: 'live',
          clientId: '1',
          serviceTypeId: 's',
          nextDueAt: DateTime.utc(2026, 10, 14),
          createdAt: now,
          updatedAt: now,
        ),
      ],
      today: now,
    );

    expect(vm.sms?.template, 'Dzień dobry {imie}, {usluga} – {termin}');
    expect(vm.sms?.service?.id, 's');
    expect(vm.sms?.dueLabel, '14.10.2026');
  });

  test('leaves missing fields null', () {
    final vm = ClientDetailViewModel.fromDomain(
      Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now),
      today: now,
    );

    expect([vm.phone, vm.phoneLabel, vm.addressLabel, vm.note], everyElement(isNull));
  });

  test('maps the equipment and takes the status from the earliest due date', () {
    final today = DateTime.utc(2026, 11, 4);
    final vm = ClientDetailViewModel.fromDomain(
      Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now),
      today: today,
      serviceTypes: [
        ServiceType(id: 's', name: 'Komin', cycleMonths: 12, createdAt: now, updatedAt: now),
      ],
      equipment: [
        Equipment(
          id: 'later',
          clientId: '1',
          serviceTypeId: 's',
          label: 'Kuchnia',
          lastVisitAt: DateTime.utc(2026, 2),
          nextDueAt: DateTime.utc(2027, 2),
          createdAt: now,
          updatedAt: now,
        ),
        Equipment(
          id: 'overdue',
          clientId: '1',
          serviceTypeId: 'deleted-type',
          lastVisitAt: DateTime.utc(2025, 11, 2),
          nextDueAt: DateTime.utc(2026, 11, 2),
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    expect(vm.status, const DueStatusViewModel(kind: DueStatusKind.overdue, count: 2));
    expect(vm.equipment.first.serviceType?.name, 'Komin');
    expect(vm.equipment.first.label, 'Kuchnia');
    expect(vm.equipment.first.lastVisitLabel, '01.02.2026');
    expect(vm.equipment.first.nextDueLabel, '01.02.2027');
    expect(vm.equipment.last.serviceType, isNull);
  });

  test('leaves deleted equipment out of the list and the status, not out of the history', () {
    final today = DateTime.utc(2026, 11, 4);
    Equipment item(String id, {DateTime? nextDueAt, DateTime? deletedAt}) => Equipment(
      id: id,
      clientId: '1',
      serviceTypeId: 's',
      label: id,
      nextDueAt: nextDueAt,
      createdAt: now,
      updatedAt: now,
      deletedAt: deletedAt,
    );
    VisitItem visitItem(String visitId, String equipmentId) => VisitItem(
      id: '$visitId-$equipmentId',
      visitId: visitId,
      equipmentId: equipmentId,
      createdAt: now,
      updatedAt: now,
    );
    final vm = ClientDetailViewModel.fromDomain(
      Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now),
      today: today,
      serviceTypes: [
        ServiceType(id: 's', name: 'Komin', cycleMonths: 12, createdAt: now, updatedAt: now),
      ],
      equipment: [
        item('Kuchnia', nextDueAt: DateTime.utc(2027, 6)),
        item('Piwnica', nextDueAt: DateTime.utc(2026), deletedAt: now),
      ],
      visits: [
        Visit(
          id: 'new',
          clientId: '1',
          doneAt: DateTime.utc(2026, 10, 2),
          priceGrosze: 18050,
          note: 'Sadza',
          createdAt: now,
          updatedAt: now,
        ),
        Visit(
          id: 'old',
          clientId: '1',
          doneAt: DateTime.utc(2025, 3),
          createdAt: now,
          updatedAt: now,
        ),
      ],
      visitItems: [
        visitItem('new', 'Piwnica'),
        visitItem('new', 'Kuchnia'),
        visitItem('gone', 'Kuchnia'),
      ],
    );

    expect(vm.equipment.map((e) => e.label), ['Kuchnia']);
    expect(vm.status?.kind, DueStatusKind.later);
    expect(vm.history.map((v) => v.id), ['new', 'old']);
    final latest = vm.history.first as ClientVisitViewModel;
    expect(latest.dateLabel, '02.10.2026');
    expect(latest.work.map((e) => e.label), ['Kuchnia', 'Piwnica']);
    expect(latest.priceLabel, '180,50');
    expect(latest.note, 'Sadza');
    expect((vm.history.last as ClientVisitViewModel).work, isEmpty);
    expect((vm.history.last as ClientVisitViewModel).priceLabel, isNull);
  });

  group('history with SMS reminders', () {
    final client = Client(id: '1', name: 'Jan', createdAt: now, updatedAt: now);

    // Built from local times, so the day is the same in every time zone.
    DateTime local(int month, int day, [int hour = 8, int minute = 0]) =>
        DateTime(2026, month, day, hour, minute).toUtc();

    Visit visit(String id, int month, int day) => Visit(
      id: id,
      clientId: '1',
      doneAt: DateTime.utc(2026, month, day),
      createdAt: now,
      updatedAt: now,
    );

    Reminder reminder(
      String id,
      DateTime sendAt, {
      ReminderStatus status = ReminderStatus.pending,
      ReminderKind kind = ReminderKind.due,
      DateTime? sentAt,
      String? error,
    }) => Reminder(
      id: id,
      clientId: '1',
      kind: kind,
      sendAt: sendAt,
      sentAt: sentAt,
      error: error,
      status: status,
      phone: '+48601234567',
      body: 'body',
      createdAt: now,
      updatedAt: now,
    );

    ClientDetailViewModel card({
      List<Visit> visits = const [],
      List<Reminder>? reminders = const [],
    }) => ClientDetailViewModel.fromDomain(
      client,
      visits: visits,
      reminders: reminders,
      today: now,
    );

    List<String> ids(ClientDetailViewModel vm) => [for (final entry in vm.history) entry.id];

    test('S250: mixes them newest day first, visits before reminders on a day', () {
      final vm = card(
        visits: [visit('v-old', 3, 1), visit('v-b', 5, 2), visit('v-a', 5, 2)],
        reminders: [
          reminder('r-morning', local(5, 2)),
          reminder('r-june', local(6, 1), kind: ReminderKind.manual),
          reminder('r-evening', local(5, 2, 20), kind: ReminderKind.appointment),
          reminder('r-april', local(4, 1)),
        ],
      );

      // The two visits of 2 May keep the order they came in.
      expect(ids(vm), ['r-june', 'v-b', 'v-a', 'r-evening', 'r-morning', 'r-april', 'v-old']);
      expect(vm.remindersFailed, isFalse);
    });

    test('S250: takes the local day of sentAt, or of sendAt without one', () {
      final vm = card(
        visits: [visit('v', 5, 2)],
        reminders: [
          reminder('sent', local(5, 1), sentAt: local(5, 3, 0, 30)),
          reminder('planned', local(5, 1, 23, 30)),
        ],
      );

      expect(ids(vm), ['sent', 'v', 'planned']);
      expect((vm.history.first as ClientReminderViewModel).dateLabel, '03.05.2026');
      expect((vm.history.last as ClientReminderViewModel).dateLabel, '01.05.2026');
    });

    test('S250: shows each status and leaves a cancelled one out', () {
      final vm = card(
        reminders: [
          for (final (index, status) in ReminderStatus.values.indexed)
            reminder(status.name, local(5, 20 - index), status: status),
        ],
      );

      expect(ids(vm), ['pending', 'sent', 'delivered', 'failed']);
      expect(
        [for (final entry in vm.history) (entry as ClientReminderViewModel).status],
        SmsStatus.values,
      );
    });

    test('S250: null reminders keep the visits and set remindersFailed', () {
      final vm = card(visits: [visit('v', 5, 2)], reminders: null);

      expect(ids(vm), ['v']);
      expect(vm.remindersFailed, isTrue);
      expect(vm, isNot(card(visits: [visit('v', 5, 2)])));
    });

    final sent = local(5, 2);
    for (final (error, sentAt, failure) in [
      ('unsupported_number', null, SmsFailure.foreignNumber),
      ('too_long', null, SmsFailure.tooLong),
      ('expired', null, SmsFailure.expired),
      // The error wins over sentAt.
      ('expired', sent, SmsFailure.expired),
      (null, sent, SmsFailure.undelivered),
      (null, null, null),
      ('smsapi: 405 UNDELIVERED', sent, SmsFailure.undelivered),
      ('smsapi: 101 AUTH', null, null),
    ]) {
      test('S251: a failed reminder with error $error, sentAt $sentAt gives $failure', () {
        final vm = card(
          reminders: [
            reminder(
              'r',
              local(5, 1),
              status: ReminderStatus.failed,
              error: error,
              sentAt: sentAt,
            ),
          ],
        );

        expect((vm.history.single as ClientReminderViewModel).failure, failure);
      });
    }

    test('S251: a reminder that did not fail has no reason', () {
      final vm = card(
        reminders: [
          reminder('r', sent, status: ReminderStatus.sent, sentAt: sent, error: 'expired'),
        ],
      );

      expect((vm.history.single as ClientReminderViewModel).failure, isNull);
    });
  });
}
