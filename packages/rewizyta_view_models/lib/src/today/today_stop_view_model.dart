import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/catalog/service_type_view_model.dart';

/// Where a stop stands on Dziś. Cancelled stops never get here: `DayPlan.of`
/// drops them.
enum TodayStopStatus() {
  planned,
  done,
  noShow,
}

/// One stop of a day on Dziś: a row, or the next-stop card.
final class const TodayStopViewModel({
  required final String appointmentId,
  required final String clientId,
  required final String name,

  /// UTC.
  required final DateTime startsAt,
  required final TodayStopStatus status,
  final String? town,

  /// E.164, for "Zadzwoń"; null hides it.
  final String? phone,

  /// The service types of the client's live equipment, each once: what the
  /// visit sheet ticks.
  final List<ServiceTypeViewModel> services = const [],
}) with Equatable {
  /// [equipment] is the client's live equipment.
  factory fromDomain(
    DayStop stop, {
    required List<Equipment> equipment,
    required List<ServiceType> serviceTypes,
  }) {
    final typeIds = {for (final item in equipment) item.serviceTypeId};
    return TodayStopViewModel(
      appointmentId: stop.appointment.id,
      clientId: stop.client.id,
      name: stop.client.name,
      startsAt: stop.appointment.startsAt,
      status: switch (stop.appointment.status) {
        AppointmentStatus.done => TodayStopStatus.done,
        AppointmentStatus.noShow => TodayStopStatus.noShow,
        AppointmentStatus.planned || AppointmentStatus.cancelled => TodayStopStatus.planned,
      },
      town: stop.client.town,
      phone: stop.client.phone,
      services: [
        for (final type in serviceTypes)
          if (typeIds.contains(type.id)) ServiceTypeViewModel.fromDomain(type),
      ],
    );
  }

  /// "town · service, service", or null when neither is known.
  String? subtitle(AppLocalizations l10n) {
    final services = this.services.map((type) => type.localizedName(l10n)).join(', ');
    final parts = [?town, if (services.isNotEmpty) services];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  List<Object?> get props => [
    appointmentId,
    clientId,
    name,
    startsAt,
    status,
    town,
    phone,
    services,
  ];
}
