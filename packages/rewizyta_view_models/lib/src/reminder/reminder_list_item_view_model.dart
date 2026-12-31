import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/reminder/sms_status.dart';

/// Why a planned reminder will not go out.
enum ReminderProblem() {
  afterPeriod,
  foreignNumber,
}

/// One SMS on the reminders screen: planned, waiting or gone.
final class const ReminderListItemViewModel({
  required final String id,
  required final String clientId,
  required final String clientName,

  /// Local midnight, so the formatters show this very day in any time zone.
  required final DateTime day,

  /// Stored reminders only.
  final SmsStatus? status,

  /// Planned reminders only.
  final ReminderProblem? problem,
}) with Equatable {
  /// How far back the sent ones are listed.
  static const recentDays = 30;

  /// The two lists of the screen: `upcoming` is planned and pending ones,
  /// soonest first; `recent` is sent, delivered and failed ones of the last
  /// [recentDays] days, newest first. Equal days go by name. Cancelled ones
  /// and those of a client not in [clients] are in neither. [today] is a
  /// calendar day.
  static ({
    List<ReminderListItemViewModel> upcoming,
    List<ReminderListItemViewModel> recent,
  })
  listsFrom({
    required Profile profile,
    required List<Client> clients,
    required List<Equipment> equipment,
    required Map<String, Appointment> bookings,
    required List<Reminder> reminders,
    required DateTime today,
  }) {
    final byId = {for (final client in clients) client.id: client};
    final since = DateTime(today.year, today.month, today.day - recentDays);
    final paidUntil = profile.paidUntil;
    final upcoming = <ReminderListItemViewModel>[];
    final recent = <ReminderListItemViewModel>[];
    for (final reminder in reminders) {
      final client = byId[reminder.clientId];
      final status = SmsStatus.fromDomain(reminder.status);
      if (client == null || status == null) continue;
      final isWaiting = status == SmsStatus.waiting;
      final moment = (isWaiting ? reminder.sendAt : reminder.sentAt ?? reminder.sendAt).toLocal();
      final day = DateTime(moment.year, moment.month, moment.day);
      if (!isWaiting && day.isBefore(since)) continue;
      (isWaiting ? upcoming : recent).add(
        ReminderListItemViewModel(
          id: reminder.id,
          clientId: client.id,
          clientName: client.name,
          day: day,
          status: status,
        ),
      );
    }
    for (final planned in plannedReminders(
      profile: profile,
      clients: clients,
      equipment: equipment,
      bookings: bookings,
      reminders: reminders,
      today: today,
    )) {
      // The rule only plans for clients of the list, each with a phone.
      final client = byId[planned.clientId]!;
      final day = planned.day;
      upcoming.add(
        ReminderListItemViewModel(
          id: '${client.id}/${planned.dueOn.toIso8601String()}/${planned.offsetDays}',
          clientId: client.id,
          clientName: client.name,
          day: DateTime(day.year, day.month, day.day),
          problem: paidUntil == null || day.isAfter(paidUntil)
              ? ReminderProblem.afterPeriod
              : isPolishNumber(client.phone!)
              ? null
              : ReminderProblem.foreignNumber,
        ),
      );
    }
    return (
      upcoming: upcoming..sort((a, b) => _compare(a.day.compareTo(b.day), a, b)),
      recent: recent..sort((a, b) => _compare(b.day.compareTo(a.day), a, b)),
    );
  }

  /// The id last, because `sort` is not stable.
  static int _compare(int byDay, ReminderListItemViewModel a, ReminderListItemViewModel b) {
    if (byDay != 0) return byDay;
    final byName = comparePolish(a.clientName, b.clientName);
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  @override
  List<Object?> get props => [id, clientId, clientName, day, status, problem];
}
