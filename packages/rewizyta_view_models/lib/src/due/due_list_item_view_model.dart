import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/catalog/service_type_view_model.dart';
import 'package:rewizyta_view_models/src/due/due_status_view_model.dart';
import 'package:rewizyta_view_models/src/formatters/date_formatter.dart';
import 'package:rewizyta_view_models/src/reminder/sms_status.dart';

/// A client on the due list: due within 60 days or overdue.
final class const DueListItemViewModel({
  required final String id,
  required final String name,
  required final DueStatusViewModel status,
  final String? town,

  /// E.164, for the "Dzwoń" button; null hides it.
  final String? phone,

  /// The service types of the equipment that is due, each once.
  final List<ServiceTypeViewModel> services = const [],

  /// When the client's open booking starts, for the "umówiony" tag; null when
  /// nothing is booked.
  final DateTime? bookingAt,

  /// Of the automatic reminder about what is due now; null without one and for
  /// a booked client.
  final SmsStatus? smsStatus,
}) with Equatable {
  /// Null when nothing of the client's is due within 60 days, so the client
  /// does not belong on the list.
  static DueListItemViewModel? fromDomain(
    Client client, {
    required List<Equipment> equipment,
    required List<ServiceType> serviceTypes,
    required DateTime today,
    DateTime? bookingAt,
    List<Reminder> reminders = const [],
  }) {
    final status = DueStatusViewModel.ofClient(equipment, today);
    if (status == null || !status.isDue) return null;
    final dueEquipment = [
      for (final item in equipment)
        if (DueStatusViewModel.fromDate(item.nextDueAt, today).isDue) item,
    ];
    final dueTypeIds = {for (final item in dueEquipment) item.serviceTypeId};
    return DueListItemViewModel(
      id: client.id,
      name: client.name,
      status: status,
      town: client.town,
      phone: client.phone,
      services: [
        for (final type in serviceTypes)
          if (dueTypeIds.contains(type.id)) ServiceTypeViewModel.fromDomain(type),
      ],
      bookingAt: bookingAt,
      smsStatus: bookingAt == null ? _smsStatus(client.id, dueEquipment, reminders) : null,
    );
  }

  /// The status of the reminder sent last about a date that is due now.
  static SmsStatus? _smsStatus(
    String clientId,
    List<Equipment> dueEquipment,
    List<Reminder> reminders,
  ) {
    // Calendar days: a UTC and a local `DateTime` are never equal.
    final dueDays = {
      for (final item in dueEquipment)
        if (item.nextDueAt case final day?) calendarDay(day),
    };
    Reminder? latest;
    for (final reminder in reminders) {
      final dueOn = reminder.dueOn;
      if (reminder.clientId != clientId ||
          reminder.kind != ReminderKind.due ||
          reminder.status == ReminderStatus.cancelled ||
          dueOn == null ||
          !dueDays.contains(calendarDay(dueOn))) {
        continue;
      }
      if (latest == null || reminder.sendAt.isAfter(latest.sendAt)) latest = reminder;
    }
    return latest == null ? null : SmsStatus.fromDomain(latest.status);
  }

  /// Every client of [clients] that is due, with its open booking from
  /// [bookings] (by client id). The one rule for Terminy and the Dziś banner,
  /// so the two never disagree. In [clients] order.
  static List<DueListItemViewModel> listFrom(
    List<Client> clients, {
    required List<Equipment> equipment,
    required List<ServiceType> serviceTypes,
    required Map<String, Appointment> bookings,
    required DateTime today,
    List<Reminder> reminders = const [],
  }) {
    final remindersByClient = <String, List<Reminder>>{};
    for (final reminder in reminders) {
      (remindersByClient[reminder.clientId] ??= []).add(reminder);
    }
    final byClient = <String, List<Equipment>>{};
    for (final item in equipment) {
      (byClient[item.clientId] ??= []).add(item);
    }
    return [
      for (final client in clients)
        ?fromDomain(
          client,
          equipment: byClient[client.id] ?? const [],
          serviceTypes: serviceTypes,
          today: today,
          bookingAt: bookings[client.id]?.startsAt,
          reminders: remindersByClient[client.id] ?? const [],
        ),
    ];
  }

  /// "town · service, service", or null when neither is known.
  String? subtitle(AppLocalizations l10n) {
    final services = this.services.map((type) => type.localizedName(l10n)).join(', ');
    final parts = [?town, if (services.isNotEmpty) services];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  List<Object?> get props => [
    id,
    name,
    status,
    town,
    phone,
    services,
    bookingAt,
    smsStatus,
  ];
}
