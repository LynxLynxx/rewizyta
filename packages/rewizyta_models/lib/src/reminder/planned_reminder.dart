import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/appointment/appointment.dart';
import 'package:rewizyta_models/src/client/client.dart';
import 'package:rewizyta_models/src/equipment/equipment.dart';
import 'package:rewizyta_models/src/profile/profile.dart';
import 'package:rewizyta_models/src/reminder/reminder.dart';

/// How far ahead reminders are worked out.
const plannedReminderDays = 30;

/// A reminder the server has not created yet, but will.
final class const PlannedReminder({
  required final String clientId,
  required final DateTime dueOn,
  required final int offsetDays,
}) with Equatable {
  /// [dueOn] minus [offsetDays]: the day it goes out.
  DateTime get day => DateTime.utc(dueOn.year, dueOn.month, dueOn.day - offsetDays);

  @override
  List<Object?> get props => [clientId, dueOn, offsetDays];
}

/// The reminders of the [plannedReminderDays] after [today] (a calendar day),
/// by the rule of `due_reminders_to_create` in
/// `supabase/schemas/synced/synced_functions.sql`: a change goes into both.
/// Today's are not worked out, the server has created them already.
///
/// [clients] and [equipment] are the live ones, [bookings] the open ones by
/// client id. In no particular order.
List<PlannedReminder> plannedReminders({
  required Profile profile,
  required List<Client> clients,
  required List<Equipment> equipment,
  required Map<String, Appointment> bookings,
  required List<Reminder> reminders,
  required DateTime today,
}) {
  if (!profile.remindersEnabled || _isBlank(profile.businessName) || _isBlank(profile.phone)) {
    return const [];
  }
  final reachable = {
    for (final client in clients)
      if (client.remindersEnabled && !_isBlank(client.phone)) client.id,
  };
  // A cancelled one holds its place too. A soft-deleted one does on the server only:
  // [reminders] are the live rows.
  final existing = {
    for (final reminder in reminders)
      if (reminder.kind == ReminderKind.due)
        if (reminder.dueOn case final dueOn?) (reminder.clientId, _day(dueOn), reminder.offsetDays),
  };
  final last = DateTime.utc(today.year, today.month, today.day + plannedReminderDays);
  // A set: pieces that share a date share one SMS.
  final planned = <PlannedReminder>{};
  for (final item in equipment) {
    final dueOn = item.nextDueAt;
    if (dueOn == null || item.isDeleted || !reachable.contains(item.clientId)) continue;
    final booking = bookings[item.clientId]?.startsAt.toLocal();
    for (final offsetDays in profile.reminderOffsetsDays) {
      final reminder = PlannedReminder(
        clientId: item.clientId,
        dueOn: _day(dueOn),
        offsetDays: offsetDays,
      );
      final day = reminder.day;
      if (!day.isAfter(today) || day.isAfter(last)) continue;
      if (booking != null && !_day(booking).isBefore(day)) continue;
      if (existing.contains((item.clientId, reminder.dueOn, offsetDays))) continue;
      planned.add(reminder);
    }
  }
  return planned.toList();
}

DateTime _day(DateTime date) => DateTime.utc(date.year, date.month, date.day);

bool _isBlank(String? text) => text == null || text.trim().isEmpty;
