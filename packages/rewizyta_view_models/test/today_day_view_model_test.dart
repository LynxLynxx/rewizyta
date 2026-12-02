import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final now = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 24);
  final tomorrow = DateTime.utc(2026, 11, 25);
  final boiler = ServiceType(
    id: 's1',
    cycleMonths: 12,
    name: 'Kocioł',
    createdAt: now,
    updatedAt: now,
  );

  DayStop stop(
    String id,
    int hour, {
    AppointmentStatus status = AppointmentStatus.planned,
    int? routePosition,
  }) => DayStop(
    appointment: Appointment(
      id: id,
      clientId: 'c$id',
      startsAt: DateTime.utc(2026, 11, 24, hour),
      status: status,
      routePosition: routePosition,
      createdAt: now,
      updatedAt: now,
    ),
    client: Client(id: 'c$id', name: id, createdAt: now, updatedAt: now),
  );

  TodayDayViewModel build(List<DayStop> stops, {DateTime? day}) => TodayDayViewModel.fromDomain(
    DayPlan.of(stops, const PlannerSettings()),
    day: day ?? today,
    today: today,
    equipmentByClient: {
      'ca': [
        Equipment(id: 'e1', clientId: 'ca', serviceTypeId: 's1', createdAt: now, updatedAt: now),
      ],
    },
    serviceTypes: [boiler],
  );

  test('keeps the route order and the day it was given', () {
    final vm = build([stop('a', 9, routePosition: 1), stop('b', 10, routePosition: 0)]);

    expect(vm.day, today);
    expect(vm.isToday, isTrue);
    expect(vm.stops.map((s) => s.appointmentId), ['b', 'a']);
    expect(vm.stops.last.services.single.name, 'Kocioł');
    expect(vm.stops.first.services, isEmpty);
  });

  test('the next stop is the first planned stop in route order, only today', () {
    final stops = [
      stop('a', 9, status: AppointmentStatus.done, routePosition: 0),
      stop('b', 11, routePosition: 1),
      stop('c', 10, routePosition: 2),
    ];

    final todayVm = build(stops);
    expect(todayVm.nextStop?.appointmentId, 'b');
    expect(todayVm.doneCount, 1);
    expect(todayVm.isAllDone, isFalse);

    final tomorrowVm = build(stops, day: tomorrow);
    expect(tomorrowVm.isToday, isFalse);
    expect(tomorrowVm.nextStop, isNull);
    expect(tomorrowVm.isAllDone, isFalse);
  });

  test('is all done today when no stop is left planned', () {
    final vm = build([
      stop('a', 9, status: AppointmentStatus.done),
      stop('b', 10, status: AppointmentStatus.noShow),
    ]);

    expect(vm.nextStop, isNull);
    expect(vm.isAllDone, isTrue);
    expect(build(const []).isAllDone, isFalse);
  });

  test('is not all done when every stop was a no-show', () {
    final vm = build([
      stop('a', 9, status: AppointmentStatus.noShow),
      stop('b', 10, status: AppointmentStatus.noShow),
    ]);

    expect(vm.nextStop, isNull);
    expect(vm.isAllDone, isFalse);
  });

  test('can optimise only when the order would change', () {
    expect(build([stop('a', 9), stop('b', 10)]).canOptimise, isFalse);
    expect(
      build([stop('a', 9, routePosition: 1), stop('b', 10, routePosition: 0)]).canOptimise,
      isTrue,
    );
    expect(build(const []).canOptimise, isFalse);
  });

  group('labels', () {
    final l10n = lookupAppLocalizations(const Locale('pl'));

    test('the subtitle counts the visits and leaves out 0 zrobione', () {
      expect(build([stop('a', 9)]).subtitle(l10n), '24.11 · 1 wizyta');
      expect(
        build([
          stop('a', 9, status: AppointmentStatus.done),
          stop('b', 10),
          stop('c', 11),
          stop('d', 12),
          stop('e', 13),
        ]).subtitle(l10n),
        '24.11 · 5 wizyt · 1 zrobione',
      );
      expect(build(const []).subtitle(l10n), '24.11 · 0 wizyt');
    });

    test('the strip reads the weekday, the date and the visits', () {
      final vm = build([stop('a', 9), stop('b', 10)], day: tomorrow);

      expect(vm.weekday(l10n), 'śr');
      expect(vm.stripLabel(l10n), 'środa 25.11, 2 wizyty');
    });
  });
}
