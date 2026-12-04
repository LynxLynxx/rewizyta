import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockAppointmentsService() extends Mock implements AppointmentsService;

class MockDayPlanService() extends Mock implements DayPlanService;

class MockClientsService() extends Mock implements ClientsService;

void main() {
  final created = DateTime.utc(2026, 11);
  // Thursday 12 November 2026, 10:00 local.
  final now = DateTime(2026, 11, 12, 10);
  final firstDay = DateTime(2026, 11, 12);

  late MockAppointmentsService appointments;
  late MockDayPlanService dayPlans;
  late MockClientsService clients;
  late StreamController<Appointment?> open;
  late StreamController<List<DayPlan>> plans;
  late StreamController<Client> client;
  late StreamController<List<DayPlan>> window;
  late BookingCubit cubit;

  DateTime at(int day, int hour) => DateTime(2026, 11, day, hour).toUtc();

  Appointment appointment(String id, DateTime startsAt, {bool isTimeFixed = false}) => Appointment(
    id: id,
    clientId: 'c1',
    startsAt: startsAt,
    isTimeFixed: isTimeFixed,
    createdAt: created,
    updatedAt: created,
  );

  DayStop stop(Appointment appointment, {double? lng}) => DayStop(
    appointment: appointment,
    client: Client(
      id: appointment.clientId,
      name: 'X',
      lat: lng == null ? null : 0,
      lng: lng,
      createdAt: created,
      updatedAt: created,
    ),
  );

  Client located({double? lng = 0}) => Client(
    id: 'c1',
    name: 'Jan',
    lat: lng == null ? null : 0,
    lng: lng,
    createdAt: created,
    updatedAt: created,
  );

  /// Fourteen plans from 12 November, each stop on its day at [lng] (0.1° is
  /// about 14.5 road km from the client at 0, 0).
  List<DayPlan> fortnight(Map<int, List<(Appointment, double)>> stops) => [
    for (var i = 0; i < 14; i++)
      DayPlan.of([
        for (final (a, lng) in stops[i] ?? const <(Appointment, double)>[]) stop(a, lng: lng),
      ], const PlannerSettings()),
  ];

  Appointment other(String id, DateTime startsAt) => Appointment(
    id: id,
    clientId: 'c-$id',
    startsAt: startsAt,
    createdAt: created,
    updatedAt: created,
  );

  /// Seven plans from 12 November; [stops] by day offset.
  List<DayPlan> week({
    PlannerSettings settings = const PlannerSettings(),
    Map<int, List<Appointment>> stops = const {},
  }) => [
    for (var i = 0; i < 7; i++)
      DayPlan.of([for (final a in stops[i] ?? const <Appointment>[]) stop(a)], settings),
  ];

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// Stubs the picker week from [start] and returns its stream.
  StreamController<List<DayPlan>> stubWeek(DateTime start) {
    final controller = StreamController<List<DayPlan>>.broadcast();
    addTearDown(controller.close);
    when(() => dayPlans.watchDays(start, 7)).thenAnswer((_) => controller.stream);
    return controller;
  }

  List<DayPlan> emptyWeek() => [
    for (var i = 0; i < 7; i++) DayPlan.of(const [], const PlannerSettings()),
  ];

  /// Inits the cubit and delivers the open booking and the week.
  Future<void> load({Appointment? booking, List<DayPlan>? days}) async {
    cubit.init('c1');
    open.add(booking);
    plans.add(days ?? week());
    await settle();
  }

  setUpAll(() => registerFallbackValue(AppointmentStatus.planned));

  setUp(() {
    appointments = MockAppointmentsService();
    dayPlans = MockDayPlanService();
    clients = MockClientsService();
    open = StreamController<Appointment?>.broadcast();
    plans = StreamController<List<DayPlan>>.broadcast();
    client = StreamController<Client>.broadcast();
    window = StreamController<List<DayPlan>>.broadcast();
    when(() => appointments.watchOpenBooking('c1')).thenAnswer((_) => open.stream);
    when(() => dayPlans.watchDays(firstDay, 7)).thenAnswer((_) => plans.stream);
    when(() => dayPlans.watchDays(firstDay, 14)).thenAnswer((_) => window.stream);
    when(() => clients.watchClient('c1')).thenAnswer((_) => client.stream);
    cubit = BookingCubit(appointments, dayPlans, clients, now: () => now);
  });

  tearDown(() async {
    await cubit.close();
    await open.close();
    await plans.close();
    await client.close();
    await window.close();
  });

  test('stays loading until the booking and the week have arrived', () async {
    cubit.init('c1');
    plans.add(week());
    await settle();

    expect(cubit.state.isLoading, isTrue);

    open.add(null);
    await settle();

    expect(cubit.state.isLoading, isFalse);
  });

  test("offers today's remaining hours first, with a week of days", () async {
    await load();

    final state = cubit.state;
    expect(state.days.map((d) => d.date), [for (var i = 0; i < 7; i++) DateTime(2026, 11, 12 + i)]);
    expect(state.selectedDay, 0);
    expect(state.slots, [for (var h = 11; h < 16; h++) at(12, h)]);
    expect(state.selectedSlot, isNull);
    expect(state.hasBooking, isFalse);
    expect(state.canGoBack, isFalse);
    expect(state.canBook, isFalse);
  });

  test('a full day shows its visits and the first day with room is chosen', () async {
    const small = PlannerSettings(slotsPerDay: 1);
    await load(
      days: week(
        settings: small,
        stops: {
          0: [appointment('a', at(12, 11))],
        },
      ),
    );

    expect(cubit.state.days.first.visitCount, 1);
    expect(cubit.state.selectedDay, 1);
    expect(cubit.state.slots, hasLength(8));
  });

  test('a week re-emitted with other settings re-grids the hours', () async {
    await load();
    cubit.selectSlot(at(12, 11));

    plans.add(week(settings: const PlannerSettings(slotMinutes: 120)));
    await settle();

    expect(cubit.state.slots, [at(12, 12), at(12, 14)]);
    expect(cubit.state.selectedSlot, isNull);

    cubit.selectSlot(at(12, 12));
    plans.add(week());
    await settle();

    expect(cubit.state.slots, [for (var h = 11; h < 16; h++) at(12, h)]);
    expect(cubit.state.selectedSlot, at(12, 12));
  });

  test('the client own booking does not take a slot while it is moved', () async {
    final own = appointment('own', at(13, 9));
    await load(
      booking: own,
      days: week(
        stops: {
          1: [own, appointment('other', at(13, 10))],
        },
      ),
    );

    cubit.selectDay(1);

    expect(cubit.state.hasBooking, isTrue);
    expect(cubit.state.days[1].visitCount, 1);
    expect(cubit.state.slots, contains(at(13, 9)));
    expect(cubit.state.slots, isNot(contains(at(13, 10))));
  });

  test('the switch starts from the open booking', () async {
    await load(booking: appointment('own', at(13, 9), isTimeFixed: true));

    expect(cubit.state.isTimeFixed, isTrue);

    cubit.setTimeFixed(value: false);

    expect(cubit.state.isTimeFixed, isFalse);
  });

  test('picking a day clears the hour, picking the same hour again unpicks it', () async {
    await load();

    cubit.selectSlot(at(12, 12));
    expect(cubit.state.selectedSlot, at(12, 12));
    expect(cubit.state.canBook, isTrue);

    cubit.selectSlot(at(12, 12));
    expect(cubit.state.selectedSlot, isNull);

    cubit
      ..selectSlot(at(12, 12))
      ..selectDay(2);
    expect(cubit.state.selectedDay, 2);
    expect(cubit.state.selectedSlot, isNull);
    expect(cubit.state.slots.first, at(14, 8));
  });

  test('an hour taken meanwhile drops out of the pick', () async {
    await load();
    cubit.selectSlot(at(12, 12));

    plans.add(
      week(
        stops: {
          0: [appointment('new', at(12, 12))],
        },
      ),
    );
    await settle();

    expect(cubit.state.selectedSlot, isNull);
    expect(cubit.state.slots, isNot(contains(at(12, 12))));
  });

  test('selectDay ignores an index outside the week', () async {
    await load();

    cubit.selectDay(9);

    expect(cubit.state.selectedDay, 0);
  });

  test('the week arrows move by seven days and stop at today', () async {
    final nextStart = DateTime(2026, 11, 19);
    final next = stubWeek(nextStart);
    await load();

    cubit.previousWeek();
    verifyNever(() => dayPlans.watchDays(DateTime(2026, 11, 5), 7));

    final before = cubit.state;
    cubit.nextWeek();
    // The old week stays on screen until the new one arrives.
    expect(cubit.state, before);
    next.add(emptyWeek());
    await settle();

    expect(cubit.state.days.first.date, nextStart);
    expect(cubit.state.canGoBack, isTrue);
    // A later week has its whole grid.
    expect(cubit.state.slots, hasLength(8));

    cubit.previousWeek();
    plans.add(week());
    await settle();
    expect(cubit.state.days.first.date, firstDay);
    expect(cubit.state.canGoBack, isFalse);
  });

  test('while a new week loads nothing can be picked or booked', () async {
    stubWeek(DateTime(2026, 11, 19));
    await load();
    cubit
      ..selectSlot(at(12, 12))
      ..nextWeek()
      ..selectSlot(at(12, 13))
      ..selectDay(2);
    await cubit.book();

    expect(cubit.state.isLoading, isFalse);
    verifyNever(
      () => appointments.book(
        clientId: any(named: 'clientId'),
        startsAt: any(named: 'startsAt'),
        isTimeFixed: any(named: 'isTimeFixed'),
      ),
    );
  });

  group('proposals', () {
    test('the sheet opens without them and they follow, nearest first', () async {
      await load();

      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.proposals, isEmpty);

      client.add(located());
      window.add(
        fortnight({
          3: [(other('far', at(15, 9)), 0.3)],
          9: [(other('near', at(21, 9)), 0.1)],
        }),
      );
      await settle();

      expect(cubit.state.proposals.map((p) => p.date), [
        DateTime(2026, 11, 21),
        DateTime(2026, 11, 15),
      ]);
      expect(cubit.state.proposals.first.km, closeTo(14.455, 0.001));
      verify(() => dayPlans.watchDays(firstDay, 14)).called(1);
    });

    test('neither the client nor the fortnight lets the sheet open early', () async {
      cubit.init('c1');
      client.add(located());
      window.add(
        fortnight({
          1: [(other('a', at(13, 9)), 0.1)],
        }),
      );
      await settle();
      expect(cubit.state.isLoading, isTrue);

      plans.add(week());
      await settle();
      expect(cubit.state.isLoading, isTrue);

      open.add(null);
      await settle();
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.proposals, hasLength(1));
    });

    test('stay empty until both the client and the fortnight have arrived', () async {
      await load();
      client.add(located());
      await settle();
      expect(cubit.state.proposals, isEmpty);

      window.add(
        fortnight({
          1: [(other('a', at(13, 9)), 0.1)],
        }),
      );
      await settle();
      expect(cubit.state.proposals, hasLength(1));
    });

    test('only the fortnight is not enough either', () async {
      await load();
      window.add(
        fortnight({
          1: [(other('a', at(13, 9)), 0.1)],
        }),
      );
      await settle();

      expect(cubit.state.proposals, isEmpty);
    });

    for (final (name, stream) in [
      ('client', () => client),
      ('fortnight', () => window),
    ]) {
      test('an error on the $name stream goes to the error channel', () async {
        await load();
        final errors = <Object>[];
        final sub = cubit.errorStream.listen(errors.add);

        stream().addError(const ClientNotFoundException('c1'));
        await settle();

        expect(errors.single, isA<LocalizedClientNotFoundException>());
        await sub.cancel();
      });
    }

    test('a client without coordinates gets none', () async {
      await load();
      client.add(located(lng: null));
      window.add(
        fortnight({
          1: [(other('a', at(13, 9)), 0.1)],
        }),
      );
      await settle();

      expect(cubit.state.proposals, isEmpty);
    });

    test("rescheduling leaves the client's own booking out", () async {
      final own = appointment('own', at(13, 9));
      await load(booking: own);
      client.add(located());
      window.add(
        fortnight({
          1: [(own, 0)],
          2: [(other('b', at(14, 9)), 0.2)],
        }),
      );
      await settle();

      expect(cubit.state.proposals.map((p) => p.date), [DateTime(2026, 11, 14)]);
    });
  });

  group('selectDate', () {
    final nextStart = DateTime(2026, 11, 19);

    test('selects a day of the shown week without moving it', () async {
      await load();
      cubit
        ..selectSlot(at(12, 12))
        ..selectDate(DateTime(2026, 11, 15));

      expect(cubit.state.selectedDay, 3);
      expect(cubit.state.selectedSlot, isNull);
      verify(() => dayPlans.watchDays(firstDay, 7)).called(1);
    });

    test('today plus six is the last day of the first week', () async {
      await load();

      cubit.selectDate(DateTime(2026, 11, 18));

      expect(cubit.state.selectedDay, 6);
      expect(cubit.state.days.first.date, firstDay);
      verify(() => dayPlans.watchDays(firstDay, 7)).called(1);
    });

    for (final (offset, index) in [(7, 0), (9, 2), (13, 6)]) {
      test('today plus $offset is day $index of the second week', () async {
        final next = stubWeek(nextStart);
        await load();

        cubit.selectDate(DateTime(2026, 11, 12 + offset));
        next.add(emptyWeek());
        await settle();

        expect(cubit.state.days.first.date, nextStart);
        expect(cubit.state.selectedDay, index);
        expect(cubit.state.canGoBack, isTrue);
      });
    }

    test('from the second week, a day of the first moves back to it', () async {
      final next = stubWeek(nextStart);
      await load();
      cubit.nextWeek();
      next.add(emptyWeek());
      await settle();

      cubit.selectDate(DateTime(2026, 11, 14));
      plans.add(week());
      await settle();

      expect(cubit.state.days.first.date, firstDay);
      expect(cubit.state.selectedDay, 2);
      expect(cubit.state.canGoBack, isFalse);
    });

    test('the proposals stay while the week of a proposed day loads', () async {
      final next = stubWeek(nextStart);
      await load();
      client.add(located());
      window.add(
        fortnight({
          9: [(other('near', at(21, 9)), 0.1)],
        }),
      );
      await settle();
      final proposals = cubit.state.proposals;
      expect(proposals, hasLength(1));

      cubit.selectDate(proposals.single.date);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.proposals, proposals);

      next.add(emptyWeek());
      await settle();
      expect(cubit.state.selectedDay, 2);
      expect(cubit.state.proposals, proposals);
    });

    test('ignores a day before today', () async {
      await load();
      final before = cubit.state;

      cubit.selectDate(DateTime(2026, 11, 10));

      expect(cubit.state, before);
      verifyNever(() => dayPlans.watchDays(DateTime(2026, 11, 5), 7));
    });
  });

  group('book', () {
    test('books the picked hour with the switch and signals the page', () async {
      when(
        () => appointments.book(
          clientId: any(named: 'clientId'),
          startsAt: any(named: 'startsAt'),
          isTimeFixed: any(named: 'isTimeFixed'),
        ),
      ).thenAnswer((_) async => appointment('a', at(12, 12)));
      await load();
      final signals = <BookingSignal>[];
      final sub = cubit.signalStream.listen(signals.add);
      cubit
        ..selectSlot(at(12, 12))
        ..setTimeFixed(value: true);

      await cubit.book();
      await settle();

      verify(
        () => appointments.book(clientId: 'c1', startsAt: at(12, 12), isTimeFixed: true),
      ).called(1);
      expect(signals, [BookingSignal.booked]);
      await sub.cancel();
    });

    test('a second tap while the first write runs writes and signals once', () async {
      final write = Completer<Appointment>();
      when(
        () => appointments.book(
          clientId: any(named: 'clientId'),
          startsAt: any(named: 'startsAt'),
          isTimeFixed: any(named: 'isTimeFixed'),
        ),
      ).thenAnswer((_) => write.future);
      await load();
      final signals = <BookingSignal>[];
      final sub = cubit.signalStream.listen(signals.add);
      cubit.selectSlot(at(12, 12));

      final first = cubit.book();
      await cubit.book();

      expect(cubit.state.isSaving, isTrue);
      expect(cubit.state.canBook, isFalse);
      write.complete(appointment('a', at(12, 12)));
      await first;
      await settle();

      verify(
        () => appointments.book(
          clientId: any(named: 'clientId'),
          startsAt: any(named: 'startsAt'),
          isTimeFixed: any(named: 'isTimeFixed'),
        ),
      ).called(1);
      expect(signals, [BookingSignal.booked]);
      await sub.cancel();
    });

    test('does nothing without a picked hour', () async {
      await load();

      await cubit.book();

      verifyNever(
        () => appointments.book(
          clientId: any(named: 'clientId'),
          startsAt: any(named: 'startsAt'),
          isTimeFixed: any(named: 'isTimeFixed'),
        ),
      );
    });

    test('a failure goes to the error channel', () async {
      when(
        () => appointments.book(
          clientId: any(named: 'clientId'),
          startsAt: any(named: 'startsAt'),
          isTimeFixed: any(named: 'isTimeFixed'),
        ),
      ).thenThrow(const AppointmentValidationException(AppointmentValidationError.inPast));
      await load();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      cubit.selectSlot(at(12, 12));

      await cubit.book();
      await settle();

      expect(errors.single, isA<LocalizedAppointmentInPastException>());
      expect(cubit.state.isSaving, isFalse);
      await sub.cancel();
    });
  });

  group('cancel', () {
    test('cancels the open booking and signals the page', () async {
      when(
        () => appointments.setStatus('own', AppointmentStatus.cancelled),
      ).thenAnswer((_) async {});
      await load(booking: appointment('own', at(13, 9)));
      final signals = <BookingSignal>[];
      final sub = cubit.signalStream.listen(signals.add);

      await cubit.cancel();
      await settle();

      verify(() => appointments.setStatus('own', AppointmentStatus.cancelled)).called(1);
      expect(signals, [BookingSignal.cancelled]);
      await sub.cancel();
    });

    test('a second tap while the first write runs cancels once', () async {
      final write = Completer<void>();
      when(
        () => appointments.setStatus('own', AppointmentStatus.cancelled),
      ).thenAnswer((_) => write.future);
      await load(booking: appointment('own', at(13, 9)));

      final first = cubit.cancel();
      await cubit.cancel();
      write.complete();
      await first;

      verify(() => appointments.setStatus('own', AppointmentStatus.cancelled)).called(1);
    });

    test('does nothing without an open booking', () async {
      await load();

      await cubit.cancel();

      verifyNever(() => appointments.setStatus(any(), any()));
    });

    test('a failure goes to the error channel', () async {
      when(
        () => appointments.setStatus('own', AppointmentStatus.cancelled),
      ).thenThrow(const AppointmentNotFoundException('own'));
      await load(booking: appointment('own', at(13, 9)));
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      await cubit.cancel();
      await settle();

      expect(errors.single, isA<LocalizedAppointmentNotFoundException>());
      await sub.cancel();
    });
  });
}
