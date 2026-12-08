import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/catalog/service_type_view_model.dart';
import 'package:rewizyta_view_models/src/formatters/address_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/km_formatter.dart';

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

  /// `ul. Polna 3, 37-100 Łańcut`, what Dojazd hands to the maps app; null
  /// hides Dojazd.
  final String? address,

  /// E.164, for "Zadzwoń"; null hides it.
  final String? phone,

  /// The service types of the client's live equipment, each once: what the
  /// visit sheet ticks.
  final List<ServiceTypeViewModel> services = const [],

  /// Estimated road km from the stop before (`DayPlan.legKm`); null while
  /// either end has no location, and for the first stop until there is a home.
  final double? legKm,

  /// Estimated driving minutes of [legKm] (`DayPlan.legMinutes`).
  final int? legMinutes,
}) with Equatable {
  /// [equipment] is the client's live equipment.
  factory fromDomain(
    DayStop stop, {
    required List<Equipment> equipment,
    required List<ServiceType> serviceTypes,
    double? legKm,
    int? legMinutes,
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
      address: formatAddress(
        addressLine: stop.client.addressLine,
        postalCode: stop.client.postalCode,
        town: stop.client.town,
      ),
      phone: stop.client.phone,
      services: [
        for (final type in serviceTypes)
          if (typeIds.contains(type.id)) ServiceTypeViewModel.fromDomain(type),
      ],
      legKm: legKm,
      legMinutes: legMinutes,
    );
  }

  /// "name · town", the week view's line; the name alone without a town.
  String get nameAndTown => [name, ?town].join(' · ');

  /// "town · service, service", or null when neither is known.
  String? subtitle(AppLocalizations l10n) {
    final services = this.services.map((type) => type.localizedName(l10n)).join(', ');
    final parts = [?town, if (services.isNotEmpty) services];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// `~3,2 km, ~5 min`, or null while the leg is unknown.
  String? legLabel(AppLocalizations l10n) => switch ((legKm, legMinutes)) {
    (final km?, final minutes?) => l10n.todayLeg(formatKm(km), minutes),
    _ => null,
  };

  /// [legLabel] in words for screen readers: `około 3,2 km, około 5 min`.
  String? legSpokenLabel(AppLocalizations l10n) => switch ((legKm, legMinutes)) {
    (final km?, final minutes?) => l10n.todayLegSpoken(formatKm(km), minutes),
    _ => null,
  };

  @override
  List<Object?> get props => [
    appointmentId,
    clientId,
    name,
    startsAt,
    status,
    town,
    address,
    phone,
    services,
    legKm,
    legMinutes,
  ];
}
