import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/client/client_equipment_view_model.dart';
import 'package:rewizyta_view_models/src/client/client_history_entry.dart';
import 'package:rewizyta_view_models/src/client/client_sms_view_model.dart';
import 'package:rewizyta_view_models/src/due/due_status_view_model.dart';
import 'package:rewizyta_view_models/src/formatters/address_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/date_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/phone_formatter.dart';
import 'package:rewizyta_view_models/src/reminder/sms_failure.dart';
import 'package:rewizyta_view_models/src/reminder/sms_status.dart';

/// The client card (`/clients/:id`).
final class const ClientDetailViewModel({
  required final String id,
  required final String name,
  required final String? phone,
  required final String? phoneLabel,
  required final String? addressLabel,
  required final String? note,

  /// False when this client gets no automatic reminders.
  final bool remindersEnabled = true,

  /// Null for a client with no equipment.
  final DueStatusViewModel? status,
  final List<ClientEquipmentViewModel> equipment = const [],

  /// The visits and the SMS reminders, newest first by calendar day.
  final List<ClientHistoryEntry> history = const [],

  /// The reminders could not be read, so [history] holds the visits only.
  final bool remindersFailed = false,

  /// When the client's open booking starts, null without one.
  final DateTime? bookingAt,

  /// What the SMS sheet starts from.
  final ClientSmsViewModel? sms,
}) with Equatable {
  /// [equipment] may include soft-deleted rows: they leave the status and the
  /// equipment list but still name the work in the [history] of [visits].
  /// [profile] fills the SMS template; null before the first pull.
  /// [reminders] are the client's; null when they could not be read.
  factory fromDomain(
    Client client, {
    Profile? profile,
    List<Equipment> equipment = const [],
    List<ServiceType> serviceTypes = const [],
    List<Visit> visits = const [],
    List<VisitItem> visitItems = const [],
    Appointment? booking,
    List<Reminder>? reminders = const [],
    required DateTime today,
  }) {
    final live = [
      for (final item in equipment)
        if (!item.isDeleted) item,
    ];
    return ClientDetailViewModel(
      id: client.id,
      name: client.name,
      phone: client.phone,
      phoneLabel: client.phone == null ? null : formatPhone(client.phone!),
      addressLabel: formatAddress(
        addressLine: client.addressLine,
        postalCode: client.postalCode,
        town: client.town,
      ),
      note: client.note,
      remindersEnabled: client.remindersEnabled,
      status: DueStatusViewModel.ofClient(live, today),
      equipment: [
        for (final item in live) ClientEquipmentViewModel.fromDomain(item, serviceTypes, today),
      ],
      history: _history(
        [
          for (final visit in visits)
            (
              calendarDay(visit.doneAt),
              ClientVisitViewModel.fromDomain(
                visit,
                items: visitItems,
                equipment: equipment,
                serviceTypes: serviceTypes,
                today: today,
              ),
            ),
        ],
        reminders ?? const [],
      ),
      remindersFailed: reminders == null,
      bookingAt: booking?.startsAt,
      sms: ClientSmsViewModel.fromDomain(
        profile,
        client: client,
        equipment: live,
        serviceTypes: serviceTypes,
      ),
    );
  }

  /// Newest day first. A day keeps its visits in the order given and puts them
  /// before its reminders, because an SMS goes out in the morning; of two
  /// reminders the later one comes first.
  static List<ClientHistoryEntry> _history(
    List<(DateTime, ClientVisitViewModel)> visits,
    List<Reminder> reminders,
  ) {
    DateTime momentOf(Reminder reminder) => reminder.sentAt ?? reminder.sendAt;
    // The id keeps two of one moment from swapping between reads.
    final latestFirst = [...reminders]
      ..sort((a, b) {
        final byMoment = momentOf(b).compareTo(momentOf(a));
        return byMoment != 0 ? byMoment : a.id.compareTo(b.id);
      });
    final rows = <(DateTime, ClientHistoryEntry)>[...visits];
    for (final reminder in latestFirst) {
      // Null for a cancelled one, which is not shown.
      final status = SmsStatus.fromDomain(reminder.status);
      if (status == null) continue;
      // The local day, in the same form as a visit's.
      final day = calendarDay(momentOf(reminder).toLocal());
      rows.add((
        day,
        ClientReminderViewModel(
          id: reminder.id,
          dateLabel: formatDate(day),
          status: status,
          failure: SmsFailure.fromDomain(reminder),
        ),
      ));
    }
    // The position breaks ties: `List.sort` alone is not stable.
    final order = List.generate(rows.length, (index) => index)
      ..sort((a, b) {
        final byDay = rows[b].$1.compareTo(rows[a].$1);
        return byDay != 0 ? byDay : a.compareTo(b);
      });
    return [for (final index in order) rows[index].$2];
  }

  @override
  List<Object?> get props => [
    id,
    name,
    phone,
    phoneLabel,
    addressLabel,
    note,
    remindersEnabled,
    status,
    equipment,
    history,
    remindersFailed,
    bookingAt,
    sms,
  ];
}
