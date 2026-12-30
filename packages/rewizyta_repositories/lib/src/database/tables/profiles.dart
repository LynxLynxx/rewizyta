import 'package:drift/drift.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/database/converters.dart';

/// Mirrors `public.profiles`, keyed by `user_id` like the server (no `id`).
/// Filled by the pull only; nothing on the phone writes it yet (M7).
/// `reminder_offsets_days` is a Postgres `integer[]`, stored as JSON text;
/// `work_start` / `work_end` keep the `time` text as pulled.
@DataClassName('ProfileRow')
class Profiles() extends Table {
  TextColumn get userId => text()();
  TextColumn get businessName => text().nullable()();
  TextColumn get ownerName => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get smsSenderName => text().nullable()();
  TextColumn get smsTemplate => text()();
  TextColumn get reminderOffsetsDays => text().map(
    TypeConverter.json2(fromJson: (json) => (json! as List<Object?>).cast<int>()),
  )();
  BoolColumn get remindersEnabled => boolean().withDefault(const Constant(true))();
  IntColumn get smsBalance => integer()();
  TextColumn get timezone => text()();
  RealColumn get homeLat => real().nullable()();
  RealColumn get homeLng => real().nullable()();
  TextColumn get workStart => text()();
  TextColumn get workEnd => text()();
  IntColumn get slotsPerDay => integer()();
  IntColumn get slotMinutes => integer()();
  IntColumn get travelSpeedKmh => integer()();
  TextColumn get routeMode => text().map(const EnumConverter(RouteMode.values))();
  TextColumn get paidUntil => text().nullable().map(const DateConverter())();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}
