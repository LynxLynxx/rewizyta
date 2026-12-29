import 'package:rewizyta_models/rewizyta_models.dart';

/// The clock every fixture is stamped with.
final t0 = DateTime.utc(2026, 9, 28, 10);

Client client({String id = 'c1', String name = 'Jan Kowalski', DateTime? deletedAt}) =>
    Client(id: id, name: name, createdAt: t0, updatedAt: t0, deletedAt: deletedAt);

Trade trade({
  String id = 't1',
  String? name = 'Kominiarz',
  TradeTemplate? template,
  int sortOrder = 0,
  DateTime? createdAt,
  DateTime? deletedAt,
}) => Trade(
  id: id,
  name: name,
  template: template,
  sortOrder: sortOrder,
  createdAt: createdAt ?? t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

ServiceType serviceType({
  String id = 's1',
  String? name = 'Przegląd przewodów kominowych',
  int cycleMonths = 12,
  String? tradeId,
  int? defaultPriceGrosze,
  ServiceTypeTemplate? template,
  int sortOrder = 0,
  DateTime? deletedAt,
}) => ServiceType(
  id: id,
  name: name,
  cycleMonths: cycleMonths,
  tradeId: tradeId,
  defaultPriceGrosze: defaultPriceGrosze,
  template: template,
  sortOrder: sortOrder,
  createdAt: t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

Equipment equipment({
  String id = 'e1',
  String clientId = 'c1',
  String serviceTypeId = 's1',
  DateTime? createdAt,
  DateTime? deletedAt,
}) => Equipment(
  id: id,
  clientId: clientId,
  serviceTypeId: serviceTypeId,
  createdAt: createdAt ?? t0,
  updatedAt: createdAt ?? t0,
  deletedAt: deletedAt,
);

Visit visit({
  String id = 'v1',
  String clientId = 'c1',
  DateTime? doneAt,
  int? priceGrosze,
  String? appointmentId,
  DateTime? deletedAt,
}) => Visit(
  id: id,
  clientId: clientId,
  doneAt: doneAt ?? DateTime.utc(2026, 9),
  priceGrosze: priceGrosze,
  appointmentId: appointmentId,
  createdAt: t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

VisitItem visitItem({
  String id = 'i1',
  String visitId = 'v1',
  String equipmentId = 'e1',
  DateTime? deletedAt,
}) => VisitItem(
  id: id,
  visitId: visitId,
  equipmentId: equipmentId,
  createdAt: t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

Appointment appointment({
  String id = 'a1',
  String clientId = 'c1',
  DateTime? startsAt,
  AppointmentStatus status = AppointmentStatus.planned,
  bool isTimeFixed = false,
  int? routePosition,
  DateTime? deletedAt,
}) => Appointment(
  id: id,
  clientId: clientId,
  startsAt: startsAt ?? DateTime.utc(2026, 10, 5, 8),
  status: status,
  isTimeFixed: isTimeFixed,
  routePosition: routePosition,
  createdAt: t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

Reminder reminder({
  String id = 'r1',
  String clientId = 'c1',
  ReminderKind kind = ReminderKind.manual,
  DateTime? sendAt,
  ReminderStatus status = ReminderStatus.pending,
  DateTime? deletedAt,
}) => Reminder(
  id: id,
  clientId: clientId,
  kind: kind,
  sendAt: sendAt ?? DateTime.utc(2026, 10, 1, 8),
  phone: '+48601234567',
  body: 'Dzień dobry, zbliża się termin przeglądu.',
  status: status,
  createdAt: t0,
  updatedAt: t0,
  deletedAt: deletedAt,
);

/// A profile as `sync_pull` sends it: `user_id`, no `id`, `time` text, an
/// integer array and a key the phone does not know.
Map<String, dynamic> profileJson({String updatedAt = '2026-09-28T10:00:00Z'}) => {
  'user_id': 'u1',
  'business_name': 'Kominiarstwo Nowak',
  'owner_name': 'Jan Nowak',
  'phone': '+48601234567',
  'sms_sender_name': null,
  'sms_template': 'Dzień dobry {imie}, zbliża się termin: {usluga} – {termin}.',
  'reminder_offsets_days': [30, 7],
  'reminders_enabled': true,
  'sms_balance': 0,
  'timezone': 'Europe/Warsaw',
  'home_lat': 52.23,
  'home_lng': 21.01,
  'work_start': '08:00:00',
  'work_end': '16:00:00',
  'slots_per_day': 8,
  'slot_minutes': 60,
  'travel_speed_kmh': 40,
  'route_mode': 'nearest_neighbour',
  'paid_until': '2027-01-31',
  'created_at': '2026-09-28T10:00:00Z',
  'updated_at': updatedAt,
  'deleted_at': null,
  'server_updated_at': '2026-09-28T10:00:01.123456+00:00',
};

Device device({String id = 'd1'}) => Device(
  id: id,
  platform: DevicePlatform.android,
  pushProvider: PushProvider.fcm,
  pushToken: 'token',
  createdAt: t0,
  updatedAt: t0,
);
