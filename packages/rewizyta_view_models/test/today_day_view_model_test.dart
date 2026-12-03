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

  /// Located on the equator at [lng] when given; 0.1° is about 14.455 road km.
  DayStop stop(
    String id,
    int hour, {
    AppointmentStatus status = AppointmentStatus.planned,
    int? routePosition,
    double? lng,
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
    client: Client(
      id: 'c$id',
      name: id,
      lat: lng == null ? null : 0,
      lng: lng,
      createdAt: now,
      updatedAt: now,
    ),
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

  group('km', () {
    test('each stop carries its leg; the first has none without a home', () {
      final vm = build([stop('a', 9, lng: 0.1), stop('b', 10, lng: 0.2), stop('c', 11)]);

      expect(vm.stops.map((s) => s.legKm), [null, closeTo(14.455, 0.001), null]);
      expect(vm.stops.map((s) => s.legMinutes), [null, 22, null]);
    });

    test('the route is known only when every stop is located', () {
      expect(
        build([stop('a', 9, lng: 0.1), stop('b', 10, lng: 0.2)]).routeKm,
        closeTo(14.455, 0.001),
      );
      expect(build([stop('a', 9, lng: 0.1), stop('b', 10)]).routeKm, isNull);
      expect(build([stop('a', 9, lng: 0.1)]).routeKm, isNull);
    });

    test('the saving is the stored route minus the shortest', () {
      final vm = build([
        stop('a', 8, lng: 0.3, routePosition: 0),
        stop('b', 9, lng: 0.1, routePosition: 1),
        stop('c', 10, lng: 0.25, routePosition: 2),
      ]);

      expect(vm.routeKm, closeTo(50.594, 0.001));
      expect(vm.savingKm, closeTo(21.683, 0.001));
    });

    test('a saving under 0.05 km, or with an unknown route, is no saving', () {
      DayStop at(String id, int hour, double lng, int position) =>
          stop(id, hour, lng: lng, routePosition: position);

      final tiny = build([at('a', 8, 0, 0), at('c', 10, 0.1002, 1), at('b', 9, 0.1, 2)]);
      final small = build([at('a', 8, 0, 0), at('c', 10, 0.101, 1), at('b', 9, 0.1, 2)]);
      final unknown = build([
        stop('a', 8, lng: 0.3, routePosition: 0),
        stop('b', 9, routePosition: 1),
        stop('c', 10, lng: 0.25, routePosition: 2),
      ]);

      expect(tiny.canOptimise, isTrue);
      expect(tiny.savingKm, isNull);
      expect(small.savingKm, closeTo(0.145, 0.001));
      expect(unknown.canOptimise, isTrue);
      expect(unknown.savingKm, isNull);
      expect(build([stop('a', 9, lng: 0.1), stop('b', 10, lng: 0.2)]).savingKm, isNull);
    });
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

    test('the subtitle adds the route km when known', () {
      expect(
        build([
          stop('a', 9, lng: 0.1, status: AppointmentStatus.done),
          stop('b', 10, lng: 0.2),
        ]).subtitle(l10n),
        '24.11 · 2 wizyty · ok. 14,5 km · 1 zrobione',
      );
      expect(build([stop('a', 9, lng: 0.1), stop('b', 10)]).subtitle(l10n), '24.11 · 2 wizyty');
    });

    test('the optimise button names the saving when there is one', () {
      final saving = build([
        stop('a', 8, lng: 0.3, routePosition: 0),
        stop('b', 9, lng: 0.1, routePosition: 1),
        stop('c', 10, lng: 0.25, routePosition: 2),
      ]);
      final unknown = build([stop('a', 9, routePosition: 1), stop('b', 10, routePosition: 0)]);

      expect(saving.optimiseLabel(l10n), 'Ułóż trasę najkrócej · 21,7 km mniej');
      expect(unknown.optimiseLabel(l10n), 'Ułóż trasę najkrócej');
    });

    test('the week summary is wolne, the count, or the count and the km', () {
      expect(build(const []).weekSummary(l10n), 'wolne');
      expect(build([stop('a', 9), stop('b', 10)]).weekSummary(l10n), '2 wiz.');
      expect(
        build([stop('a', 9, lng: 0.1), stop('b', 10, lng: 0.2)]).weekSummary(l10n),
        '2 wiz. · 14,5 km',
      );
    });

    test('the strip reads the weekday, the date and the visits', () {
      final vm = build([stop('a', 9), stop('b', 10)], day: tomorrow);

      expect(vm.weekday(l10n), 'śr');
      expect(vm.stripLabel(l10n), 'środa 25.11, 2 wizyty');
    });
  });
}
