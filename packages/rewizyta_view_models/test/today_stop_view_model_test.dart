import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final now = DateTime.utc(2026);
  final l10n = lookupAppLocalizations(const Locale('pl'));
  final startsAt = DateTime.utc(2026, 11, 24, 9);
  final chimney = ServiceType(
    id: 's1',
    cycleMonths: 12,
    template: ServiceTypeTemplate.chimneyInspection,
    createdAt: now,
    updatedAt: now,
  );
  final boiler = ServiceType(
    id: 's2',
    cycleMonths: 12,
    name: 'Kocioł',
    createdAt: now,
    updatedAt: now,
  );

  DayStop stop({String? town, AppointmentStatus status = AppointmentStatus.done}) => DayStop(
    appointment: Appointment(
      id: 'a1',
      clientId: 'c1',
      startsAt: startsAt,
      status: status,
      createdAt: now,
      updatedAt: now,
    ),
    client: Client(
      id: 'c1',
      name: 'Jan',
      phone: '+48601234567',
      town: town,
      createdAt: now,
      updatedAt: now,
    ),
  );
  Equipment equipment(String id, String serviceTypeId) => Equipment(
    id: id,
    clientId: 'c1',
    serviceTypeId: serviceTypeId,
    createdAt: now,
    updatedAt: now,
  );

  test('maps the stop and names each service of the equipment once, in catalogue order', () {
    final vm = TodayStopViewModel.fromDomain(
      stop(town: 'Nysa'),
      equipment: [equipment('e1', 's2'), equipment('e2', 's1'), equipment('e3', 's2')],
      serviceTypes: [chimney, boiler],
    );

    expect(vm.appointmentId, 'a1');
    expect(vm.clientId, 'c1');
    expect(vm.name, 'Jan');
    expect(vm.phone, '+48601234567');
    expect(vm.startsAt, startsAt);
    expect(vm.status, TodayStopStatus.done);
    expect(vm.subtitle(l10n), 'Nysa · Przegląd przewodów kominowych, Kocioł');
  });

  test('maps planned and no-show to their own status', () {
    TodayStopStatus statusOf(AppointmentStatus status) => TodayStopViewModel.fromDomain(
      stop(status: status),
      equipment: const [],
      serviceTypes: const [],
    ).status;

    expect(statusOf(AppointmentStatus.planned), TodayStopStatus.planned);
    expect(statusOf(AppointmentStatus.noShow), TodayStopStatus.noShow);
  });

  test('carries the leg and labels it with the km and minutes when known', () {
    TodayStopViewModel build(double? legKm, int? legMinutes) => TodayStopViewModel.fromDomain(
      stop(),
      equipment: const [],
      serviceTypes: const [],
      legKm: legKm,
      legMinutes: legMinutes,
    );

    expect((build(3.24, 5).legKm, build(3.24, 5).legMinutes), (3.24, 5));
    expect(build(3.24, 5).legLabel(l10n), '~3,2 km, ~5 min');
    expect(build(3.24, 5).legSpokenLabel(l10n), 'około 3,2 km, około 5 min');
    for (final (km, minutes) in [(null, null), (3.24, null), (null, 5)]) {
      expect(build(km, minutes).legLabel(l10n), isNull);
      expect(build(km, minutes).legSpokenLabel(l10n), isNull);
    }
  });

  test('the address is what Dojazd hands to maps, null without one', () {
    final located = DayStop(
      appointment: stop().appointment,
      client: Client(
        id: 'c1',
        name: 'Jan',
        addressLine: 'ul. Polna 3',
        postalCode: '37-100',
        town: 'Łańcut',
        note: 'pies',
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(
      TodayStopViewModel.fromDomain(located, equipment: const [], serviceTypes: const []).address,
      'ul. Polna 3, 37-100 Łańcut',
    );
    expect(
      TodayStopViewModel.fromDomain(stop(), equipment: const [], serviceTypes: const []).address,
      isNull,
    );
  });

  test('the subtitle drops what is unknown', () {
    TodayStopViewModel build({String? town, List<Equipment> items = const []}) =>
        TodayStopViewModel.fromDomain(
          stop(town: town),
          equipment: items,
          serviceTypes: [chimney, boiler],
        );

    expect(build(town: 'Nysa').subtitle(l10n), 'Nysa');
    expect(build(items: [equipment('e1', 's2')]).subtitle(l10n), 'Kocioł');
    expect(build().subtitle(l10n), isNull);
  });

  test('nameAndTown is the name alone without a town', () {
    String build(String? town) => TodayStopViewModel.fromDomain(
      stop(town: town),
      equipment: const [],
      serviceTypes: const [],
    ).nameAndTown;

    expect(build('Nysa'), 'Jan · Nysa');
    expect(build(null), 'Jan');
  });
}
