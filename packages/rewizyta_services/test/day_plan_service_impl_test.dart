import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

void main() {
  final earlier = DateTime.utc(2026, 11);
  final now = DateTime.utc(2026, 11, 12, 7);
  final day = DateTime.utc(2026, 11, 12);
  final from = DateTime(2026, 11, 12);
  final to = DateTime(2026, 11, 13);
  const settings = PlannerSettings(home: (lat: 0, lng: 0));
  late MockAppointmentsRepository appointments;
  late MockProfilesRepository profiles;
  late FakeTransactionRunner transaction;
  late DayPlanServiceImpl service;

  /// Appointment [id] at [hour], at a client on the equator at [lng] (no
  /// coordinates without it).
  DayStop stop(
    String id,
    int hour, {
    double? lng,
    bool fixed = false,
    int? position,
    AppointmentStatus status = AppointmentStatus.planned,
  }) => DayStop(
    appointment: Appointment(
      id: id,
      clientId: 'c-$id',
      startsAt: DateTime.utc(2026, 11, 12, hour),
      isTimeFixed: fixed,
      routePosition: position,
      status: status,
      createdAt: earlier,
      updatedAt: earlier,
    ),
    client: Client(
      id: 'c-$id',
      name: id,
      lat: lng == null ? null : 0,
      lng: lng,
      createdAt: earlier,
      updatedAt: earlier,
    ),
  );

  void stubDay(List<DayStop> stops) =>
      when(() => appointments.findStopsBetween(from, to)).thenAnswer((_) async => stops);

  List<(String, int?, DateTime)> upserted() => [
    for (final a in verify(() => appointments.upsert(captureAny())).captured.cast<Appointment>())
      (a.id, a.routePosition, a.updatedAt),
  ];

  setUpAll(() => registerFallbackValue(stop('fallback', 8).appointment));

  setUp(() {
    appointments = MockAppointmentsRepository();
    profiles = MockProfilesRepository();
    transaction = FakeTransactionRunner();
    when(() => appointments.upsert(any())).thenAnswer((_) async {});
    // Maps to [settings].
    when(() => profiles.watch()).thenAnswer((_) => Stream.value(profile(homeLat: 0, homeLng: 0)));
    service = DayPlanServiceImpl(appointments, profiles, transaction, now: () => now);
  });

  group('watchDay', () {
    test("emits the local day's plan with the settings, cancelled stops dropped", () async {
      final stops = [
        stop('a', 8, lng: 0.1),
        stop('gone', 9, status: AppointmentStatus.cancelled),
        stop('b', 10),
      ];
      when(() => appointments.watchStopsBetween(from, to)).thenAnswer((_) => Stream.value(stops));

      final plan = await service.watchDay(day).first;

      expect(plan, DayPlan.of(stops, settings));
      expect(plan.stops.map((s) => s.appointment.id), ['a', 'b']);
      expect(plan.settings, settings);
    });

    test('plans again with the new settings when a pull changes the profile', () async {
      final stops = StreamController<List<DayStop>>.broadcast();
      final pulled = StreamController<Profile?>.broadcast();
      addTearDown(stops.close);
      addTearDown(pulled.close);
      when(() => appointments.watchStopsBetween(from, to)).thenAnswer((_) => stops.stream);
      when(() => profiles.watch()).thenAnswer((_) => pulled.stream);
      final plans = <DayPlan>[];
      final subscription = service.watchDay(day).listen(plans.add);
      addTearDown(subscription.cancel);

      stops.add([stop('a', 8)]);
      pulled.add(null);
      await pumpEventQueue();
      pulled.add(profile(slotMinutes: 120));
      await pumpEventQueue();

      expect(plans.map((p) => p.settings), [
        const PlannerSettings(),
        const PlannerSettings(slotMinutes: 120),
      ]);
    });

    test('ignores the time and crosses into the next year', () async {
      final end = (DateTime(2026, 12, 31), DateTime(2027));
      when(
        () => appointments.watchStopsBetween(end.$1, end.$2),
      ).thenAnswer((_) => Stream.value(const []));

      await service.watchDay(DateTime(2026, 12, 31, 23, 59)).first;

      verify(() => appointments.watchStopsBetween(end.$1, end.$2)).called(1);
    });
  });

  group('watchDays', () {
    test('groups one query by local day, with an empty plan for a free day', () async {
      final stops = [
        stop('a', 8, lng: 0.1),
        stop('gone', 9, status: AppointmentStatus.cancelled),
        stop('c', 8).copyWithDay(14),
      ];
      final range = (DateTime(2026, 11, 12), DateTime(2026, 11, 15));
      when(
        () => appointments.watchStopsBetween(range.$1, range.$2),
      ).thenAnswer((_) => Stream.value(stops));

      final plans = await service.watchDays(DateTime(2026, 11, 12, 18), 3).first;

      expect(plans.map((p) => p.stops.map((s) => s.appointment.id).toList()), [
        ['a'],
        <String>[],
        ['c'],
      ]);
      expect(plans.every((p) => p.settings == settings), isTrue);
    });

    test('plans every day again when a pull changes the profile', () async {
      final range = (DateTime(2026, 11, 12), DateTime(2026, 11, 14));
      final stops = StreamController<List<DayStop>>.broadcast();
      final pulled = StreamController<Profile?>.broadcast();
      addTearDown(stops.close);
      addTearDown(pulled.close);
      when(() => appointments.watchStopsBetween(range.$1, range.$2))
          .thenAnswer((_) => stops.stream);
      when(() => profiles.watch()).thenAnswer((_) => pulled.stream);
      final emissions = <List<DayPlan>>[];
      final subscription = service.watchDays(day, 2).listen(emissions.add);
      addTearDown(subscription.cancel);

      stops.add([stop('a', 8)]);
      pulled.add(null);
      await pumpEventQueue();
      pulled.add(profile(slotMinutes: 120));
      await pumpEventQueue();

      expect(emissions.map((plans) => plans.map((p) => p.settings)), [
        [const PlannerSettings(), const PlannerSettings()],
        [const PlannerSettings(slotMinutes: 120), const PlannerSettings(slotMinutes: 120)],
      ]);
    });
  });

  group('optimiseDay', () {
    test('writes the optimised order to every stop in one transaction', () async {
      stubDay([
        stop('A', 8, lng: 0.3),
        stop('F', 9, lng: 0.5, fixed: true),
        stop('B', 10, lng: 0.1),
        stop('C', 11, lng: 0.2),
      ]);

      await service.optimiseDay(day);

      expect(transaction.runs, 1);
      expect(upserted(), [('B', 0, now), ('F', 1, now), ('A', 2, now), ('C', 3, now)]);
    });

    test("starts from the earliest located stop without the profile's home", () async {
      when(() => profiles.watch()).thenAnswer((_) => Stream.value(profile()));
      stubDay([stop('A', 8, lng: 0.3), stop('B', 10, lng: 0.1), stop('C', 11, lng: 0.2)]);

      await service.optimiseDay(day);

      expect(upserted(), [('A', 0, now), ('C', 1, now), ('B', 2, now)]);
    });

    test('stamps each moved stop past its own updatedAt', () async {
      DayStop ahead(DayStop stop, int hours) => DayStop(
        appointment: stop.appointment.copyWith(updatedAt: now.add(Duration(hours: hours))),
        client: stop.client,
      );
      stubDay([ahead(stop('A', 8, lng: 0.2), 1), ahead(stop('B', 10, lng: 0.1), 2)]);

      await service.optimiseDay(day);

      const tick = Duration(microseconds: 1);
      expect(upserted(), [
        ('B', 0, now.add(const Duration(hours: 2)).add(tick)),
        ('A', 1, now.add(const Duration(hours: 1)).add(tick)),
      ]);
    });

    test('reads the profile before the transaction opens', () async {
      bool? inTransaction;
      when(() => profiles.watch()).thenAnswer((_) {
        inTransaction = transaction.isRunning;
        return Stream.value(profile(homeLat: 0, homeLng: 0));
      });
      stubDay([stop('A', 8, lng: 0.3), stop('B', 10, lng: 0.1)]);

      await service.optimiseDay(day);

      expect(inTransaction, isFalse);
    });

    test('writes only the stops whose position changes', () async {
      stubDay([
        stop('A', 8, lng: 0.3, position: 3),
        stop('F', 9, lng: 0.5, fixed: true, position: 1),
        stop('B', 10, lng: 0.1, position: 0),
        stop('C', 11, lng: 0.2, position: 2),
      ]);

      await service.optimiseDay(day);

      expect(upserted(), [('A', 2, now), ('C', 3, now)]);
    });

    test('writes nothing when a gappy stored order is already the optimised one', () async {
      stubDay([stop('A', 8, lng: 0.1, position: 0), stop('B', 9, lng: 0.2, position: 5)]);

      await service.optimiseDay(day);

      verifyNever(() => appointments.upsert(any()));
    });

    test('writes nothing without coordinates while the day is unordered', () async {
      stubDay([stop('a', 8), stop('b', 9), stop('c', 10)]);

      await service.optimiseDay(day);

      expect(transaction.runs, 1);
      verifyNever(() => appointments.upsert(any()));
    });
  });

  group('reorder', () {
    final stops = [
      stop('x', 8, position: 0),
      stop('y', 9, position: 1),
      stop('z', 10, position: 2),
    ];

    test('puts the listed stops first, ignoring unknown and repeated ids', () async {
      stubDay(stops);

      await service.reorder(DateTime(2026, 11, 12, 23, 59), ['z', 'ghost', 'z']);

      expect(transaction.runs, 1);
      expect(upserted(), [('z', 0, now), ('x', 1, now), ('y', 2, now)]);
    });

    test('writes nothing for the current order', () async {
      stubDay(stops);

      await service.reorder(day, ['x', 'y', 'z']);

      verifyNever(() => appointments.upsert(any()));
    });
  });
}

extension on DayStop {
  /// The same stop on [day] of November 2026, at the same UTC time.
  DayStop copyWithDay(int day) {
    final start = appointment.startsAt;
    return DayStop(
      appointment: appointment.copyWith(
        startsAt: DateTime.utc(2026, 11, day, start.hour, start.minute),
      ),
      client: client,
    );
  }
}
