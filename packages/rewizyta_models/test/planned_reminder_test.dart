import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:test/test.dart';

final _stamp = DateTime.utc(2026);
final _today = DateTime.utc(2026, 11, 4);

/// [days] after today.
DateTime _inDays(int days) => DateTime.utc(2026, 11, 4 + days);

Profile _profile({
  String? businessName = 'Kominy Nowak',
  String? phone = '+48601234567',
  bool enabled = true,
  List<int> offsets = const [14, 3],
}) => Profile(
  userId: 'u1',
  businessName: businessName,
  phone: phone,
  smsTemplate: 'x',
  reminderOffsetsDays: offsets,
  remindersEnabled: enabled,
  smsBalance: 0,
  timezone: 'Europe/Warsaw',
  workStart: '08:00:00',
  workEnd: '16:00:00',
  slotsPerDay: 6,
  slotMinutes: 60,
  travelSpeedKmh: 40,
  routeMode: RouteMode.nearestNeighbour,
  createdAt: _stamp,
  updatedAt: _stamp,
);

Client _client(String id, {String? phone = '+48601234567'}) =>
    Client(id: id, name: id, phone: phone, createdAt: _stamp, updatedAt: _stamp);

Equipment _equipment(String clientId, DateTime? nextDueAt, {String? id, DateTime? deletedAt}) =>
    Equipment(
      id: id ?? 'e-$clientId',
      clientId: clientId,
      serviceTypeId: 's',
      nextDueAt: nextDueAt,
      createdAt: _stamp,
      updatedAt: _stamp,
      deletedAt: deletedAt,
    );

/// A booking at [hour]:[minute] local time, [days] after today, stored as UTC.
Appointment _booking(int days, {int hour = 12, int minute = 0}) => Appointment(
  id: 'a',
  clientId: 'c',
  startsAt: DateTime(2026, 11, 4 + days, hour, minute).toUtc(),
  createdAt: _stamp,
  updatedAt: _stamp,
);

Reminder _reminder(
  DateTime dueOn,
  int offsetDays, {
  ReminderStatus status = ReminderStatus.pending,
  ReminderKind kind = ReminderKind.due,
  String clientId = 'c',
}) => Reminder(
  id: 'r',
  clientId: clientId,
  kind: kind,
  status: status,
  dueOn: dueOn,
  offsetDays: offsetDays,
  sendAt: _stamp,
  phone: '+48601234567',
  body: 'x',
  createdAt: _stamp,
  updatedAt: _stamp,
);

List<PlannedReminder> _plan({
  Profile? profile,
  List<Client>? clients,
  List<Equipment>? equipment,
  Appointment? booking,
  List<Reminder> reminders = const [],
}) => plannedReminders(
  profile: profile ?? _profile(),
  clients: clients ?? [_client('c')],
  equipment: equipment ?? [_equipment('c', _inDays(20))],
  bookings: {'c': ?booking},
  reminders: reminders,
  today: _today,
);

void main() {
  PlannedReminder planned(int dueIn, int offset) =>
      PlannedReminder(clientId: 'c', dueOn: _inDays(dueIn), offsetDays: offset);

  group('S243', () {
    test('one per offset, on the due date minus the offset', () {
      final result = _plan();

      expect(result, unorderedEquals([planned(20, 14), planned(20, 3)]));
      expect(result.map((r) => r.day), unorderedEquals([_inDays(6), _inDays(17)]));
    });

    test('two pieces with one due date give one, two dates give two', () {
      final profile = _profile(offsets: [3]);
      final same = [
        _equipment('c', _inDays(20), id: '1'),
        _equipment('c', _inDays(20), id: '2'),
      ];
      final different = [
        _equipment('c', _inDays(20), id: '1'),
        _equipment('c', _inDays(21), id: '2'),
      ];

      expect(_plan(profile: profile, equipment: same), [planned(20, 3)]);
      expect(_plan(profile: profile, equipment: different), hasLength(2));
    });

    test('none without a phone, a due date, a client in the book or a live piece', () {
      expect(_plan(clients: [_client('c', phone: null)]), isEmpty);
      expect(_plan(clients: [_client('c', phone: '  ')]), isEmpty);
      expect(_plan(equipment: [_equipment('c', null)]), isEmpty);
      expect(_plan(equipment: [_equipment('other', _inDays(20))]), isEmpty);
      expect(_plan(equipment: [_equipment('c', _inDays(20), deletedAt: _stamp)]), isEmpty);
    });

    test('S465: leaves out a client with reminders off, not another client', () {
      final result = _plan(
        clients: [_client('c').copyWith(remindersEnabled: false), _client('d')],
        equipment: [_equipment('c', _inDays(20)), _equipment('d', _inDays(20))],
      );

      expect(result, isNotEmpty);
      expect(result.map((r) => r.clientId), everyElement('d'));
    });

    test('none with reminders off or without the business name or phone', () {
      for (final profile in [
        _profile(enabled: false),
        _profile(businessName: null),
        _profile(businessName: '  '),
        _profile(phone: null),
        _profile(phone: ''),
      ]) {
        expect(_plan(profile: profile), isEmpty);
      }
    });
  });

  group('S244', () {
    test('today is out, tomorrow and day 30 are in, day 31 is out', () {
      for (final (days, count) in [(0, 0), (1, 1), (30, 1), (31, 0), (-1, 0)]) {
        final result = _plan(
          profile: _profile(offsets: [3]),
          equipment: [_equipment('c', _inDays(days + 3))],
        );

        expect(result, hasLength(count), reason: 'day $days');
      }
    });

    test('a booking counts on the day of sending or later, by its local day', () {
      // Sent on day 6.
      final profile = _profile(offsets: [14]);

      expect(_plan(profile: profile, booking: _booking(5, hour: 23, minute: 30)), hasLength(1));
      expect(_plan(profile: profile, booking: _booking(6, hour: 0, minute: 30)), isEmpty);
      expect(_plan(profile: profile, booking: _booking(7)), isEmpty);
    });

    test('a stored reminder of the same key takes its place, a cancelled one too', () {
      final profile = _profile(offsets: [14]);
      for (final status in [ReminderStatus.pending, ReminderStatus.cancelled]) {
        expect(
          _plan(
            profile: profile,
            reminders: [_reminder(_inDays(20), 14, status: status)],
          ),
          isEmpty,
        );
      }
      for (final other in [
        _reminder(_inDays(21), 14),
        _reminder(_inDays(20), 3),
        _reminder(_inDays(20), 14, clientId: 'other'),
        _reminder(_inDays(20), 14, kind: ReminderKind.manual),
      ]) {
        expect(_plan(profile: profile, reminders: [other]), hasLength(1));
      }
    });
  });

  test('days and a booking count the same across the spring clock change', () {
    List<PlannedReminder> planned(DateTime booking) => plannedReminders(
      profile: _profile(offsets: const [3]),
      clients: [_client('c')],
      equipment: [_equipment('c', DateTime.utc(2027, 4))],
      bookings: {'c': _booking(0).copyWith(startsAt: booking.toUtc())},
      reminders: const [],
      today: DateTime.utc(2027, 3, 27),
    );

    expect(planned(DateTime(2027, 3, 28, 23, 30)).single.day, DateTime.utc(2027, 3, 29));
    expect(planned(DateTime(2027, 3, 29, 0, 30)), isEmpty);
  });
}
