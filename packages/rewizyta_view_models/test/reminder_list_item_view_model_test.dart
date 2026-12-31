import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final stamp = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 4);

  Profile profile({DateTime? paidUntil}) => Profile(
    userId: 'u1',
    businessName: 'Kominy Nowak',
    phone: '+48601234567',
    smsTemplate: 'x',
    reminderOffsetsDays: const [3],
    paidUntil: paidUntil,
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 6,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: stamp,
    updatedAt: stamp,
  );

  Client client(String name, {String phone = '+48601234567'}) =>
      Client(id: name, name: name, phone: phone, createdAt: stamp, updatedAt: stamp);

  /// Planned [days] after today.
  Equipment equipment(String clientId, int days) => Equipment(
    id: 'e-$clientId',
    clientId: clientId,
    serviceTypeId: 's',
    nextDueAt: DateTime.utc(2026, 11, 4 + days + 3),
    createdAt: stamp,
    updatedAt: stamp,
  );

  /// [days] after today, at local noon.
  DateTime at(int days) => DateTime(2026, 11, 4 + days, 12).toUtc();

  Reminder reminder(
    String id,
    String clientId,
    ReminderStatus status, {
    required DateTime sendAt,
    DateTime? sentAt,
  }) => Reminder(
    id: id,
    clientId: clientId,
    kind: ReminderKind.due,
    status: status,
    sendAt: sendAt,
    sentAt: sentAt,
    phone: '+48601234567',
    body: 'x',
    createdAt: stamp,
    updatedAt: stamp,
  );

  ({List<ReminderListItemViewModel> upcoming, List<ReminderListItemViewModel> recent}) lists({
    required List<Client> clients,
    List<Equipment> items = const [],
    List<Reminder> reminders = const [],
    DateTime? paidUntil,
  }) => ReminderListItemViewModel.listsFrom(
    profile: profile(paidUntil: paidUntil ?? DateTime.utc(2027)),
    clients: clients,
    equipment: items,
    bookings: const {},
    reminders: reminders,
    today: today,
  );

  test('S245: upcoming is planned and pending, soonest first, then by name', () {
    final result = lists(
      clients: [client('Zofia'), client('Łukasz'), client('Lena')],
      items: [equipment('Zofia', 2), equipment('Łukasz', 5)],
      reminders: [reminder('r1', 'Lena', ReminderStatus.pending, sendAt: at(5))],
    );

    expect(result.upcoming.map((i) => i.clientName), ['Zofia', 'Lena', 'Łukasz']);
    expect(result.upcoming.map((i) => i.day), [
      DateTime(2026, 11, 6),
      DateTime(2026, 11, 9),
      DateTime(2026, 11, 9),
    ]);
    expect(result.upcoming.map((i) => i.status), [null, SmsStatus.waiting, null]);
    expect(result.recent, isEmpty);
  });

  test('S245: recent is newest first, then by name, by sentAt and else sendAt', () {
    final result = lists(
      clients: [client('Anna'), client('Ola'), client('Ewa')],
      reminders: [
        reminder('1', 'Ola', ReminderStatus.delivered, sendAt: at(-2), sentAt: at(-2)),
        reminder('2', 'Anna', ReminderStatus.failed, sendAt: at(-2)),
        reminder('3', 'Ewa', ReminderStatus.sent, sendAt: at(-9), sentAt: at(-1)),
      ],
    );

    expect(result.recent.map((i) => i.clientName), ['Ewa', 'Anna', 'Ola']);
    expect(result.recent.map((i) => i.status), [
      SmsStatus.sent,
      SmsStatus.failed,
      SmsStatus.delivered,
    ]);
    expect(result.recent.first.day, DateTime(2026, 11, 3));
    expect(result.upcoming, isEmpty);
  });

  test('S245: older than 30 days, cancelled and a deleted client are left out', () {
    final result = lists(
      clients: [client('Anna')],
      reminders: [
        reminder('30', 'Anna', ReminderStatus.sent, sendAt: at(-30)),
        reminder('31', 'Anna', ReminderStatus.sent, sendAt: at(-31)),
        reminder('c', 'Anna', ReminderStatus.cancelled, sendAt: at(-1)),
        reminder('gone', 'deleted', ReminderStatus.sent, sendAt: at(-1)),
        reminder('gone2', 'deleted', ReminderStatus.pending, sendAt: at(1)),
      ],
    );

    expect(result.recent.map((i) => i.id), ['30']);
    expect(result.upcoming, isEmpty);
  });

  test('S245: after the period, also without one, and the paid day itself has none', () {
    ReminderProblem? problemOf({required DateTime? paidUntil, String phone = '+48601234567'}) =>
        ReminderListItemViewModel.listsFrom(
          profile: profile(paidUntil: paidUntil),
          clients: [client('Anna', phone: phone)],
          equipment: [equipment('Anna', 5)],
          bookings: const {},
          reminders: const [],
          today: today,
        ).upcoming.single.problem;

    expect(problemOf(paidUntil: DateTime.utc(2026, 11, 9)), isNull);
    expect(problemOf(paidUntil: DateTime.utc(2026, 11, 8)), ReminderProblem.afterPeriod);
    expect(problemOf(paidUntil: null), ReminderProblem.afterPeriod);
    expect(
      problemOf(paidUntil: DateTime.utc(2026, 11, 9), phone: '+4930123456'),
      ReminderProblem.foreignNumber,
    );
    // The period wins over the number.
    expect(
      problemOf(paidUntil: DateTime.utc(2026, 11, 8), phone: '+4930123456'),
      ReminderProblem.afterPeriod,
    );
  });

  test('a message sent just after local midnight stands under that local day', () {
    final sentAt = DateTime(2026, 11, 4, 0, 30).toUtc();
    final result = lists(
      clients: [client('a')],
      reminders: [reminder('r', 'a', ReminderStatus.sent, sendAt: sentAt, sentAt: sentAt)],
    );

    expect(result.recent.single.day, DateTime(2026, 11, 4));
  });
}
