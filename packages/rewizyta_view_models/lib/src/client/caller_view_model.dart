import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/client/client_equipment_view_model.dart';
import 'package:rewizyta_view_models/src/due/due_status_view_model.dart';
import 'package:rewizyta_view_models/src/formatters/address_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/date_formatter.dart';

/// The card over an incoming call.
final class const CallerViewModel({
  required final String name,

  /// Null when several clients have the number: the card opens none of them.
  final String? clientId,

  /// Null for a client with no equipment.
  final DueStatusViewModel? status,

  /// The earliest due first, rows without a due date last.
  final List<ClientEquipmentViewModel> equipment = const [],

  /// The date of the newest visit.
  final String? lastVisitLabel,
  final String? addressLabel,
}) with Equatable {
  /// [clients] are those with the calling number. With more than one, which of
  /// them is calling is not known, so only their names are kept. [equipment]
  /// and [visits] may include soft-deleted rows; they are left out.
  factory fromDomain(
    List<Client> clients, {
    List<Equipment> equipment = const [],
    List<ServiceType> serviceTypes = const [],
    List<Visit> visits = const [],
    required DateTime today,
  }) {
    final name = clients.map((client) => client.name).join(', ');
    if (clients.length != 1) return CallerViewModel(name: name);
    final client = clients.single;
    final live = [
      for (final item in equipment)
        if (!item.isDeleted) item,
    ]..sort(_byDue);
    final visited = [
      for (final visit in visits)
        if (!visit.isDeleted) visit.doneAt,
    ]..sort();
    return CallerViewModel(
      name: name,
      clientId: client.id,
      status: DueStatusViewModel.ofClient(live, today),
      equipment: [
        for (final item in live) ClientEquipmentViewModel.fromDomain(item, serviceTypes, today),
      ],
      lastVisitLabel: visited.isEmpty ? null : formatDate(visited.last),
      addressLabel: formatAddress(
        addressLine: client.addressLine,
        postalCode: client.postalCode,
        town: client.town,
      ),
    );
  }

  /// Ties go to the row added first, so the card reads the same on every call.
  static int _byDue(Equipment a, Equipment b) {
    final due = switch ((a.nextDueAt, b.nextDueAt)) {
      (final first?, final second?) => first.compareTo(second),
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
    };
    if (due != 0) return due;
    final created = a.createdAt.compareTo(b.createdAt);
    return created != 0 ? created : a.id.compareTo(b.id);
  }

  /// The texts `Caller.kt` shows. A line with nothing to say has no key.
  Map<String, String> toCard(AppLocalizations l10n) {
    // A set keeps the order and writes the same text once.
    final texts = {
      for (final item in equipment) ?item.label ?? item.serviceType?.localizedName(l10n),
    };
    return {
      'name': name,
      if (status case final status?) ...{
        'status': status.localizedLabel(l10n),
        'tag': switch (status.kind) {
          DueStatusKind.overdue => 'overdue',
          DueStatusKind.today || DueStatusKind.soon => 'soon',
          DueStatusKind.later || DueStatusKind.none => 'later',
        },
      },
      if (texts.isNotEmpty) 'equipment': texts.join(', '),
      if (lastVisitLabel case final date?) ...{
        'lastVisitLabel': l10n.clientFormLastVisit,
        'lastVisit': date,
      },
      'address': ?addressLabel,
      if (clientId case final id?) ...{'clientId': id, 'openLabel': l10n.callerCardOpen},
    };
  }

  @override
  List<Object?> get props => [name, clientId, status, equipment, lastVisitLabel, addressLabel];
}
