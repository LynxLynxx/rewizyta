import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockDayPlanService() extends Mock implements DayPlanService;

class MockClientsService() extends Mock implements ClientsService;

class MockEquipmentService() extends Mock implements EquipmentService;

class MockCatalogService() extends Mock implements CatalogService;

class MockAppointmentsService() extends Mock implements AppointmentsService;

void main() {
  final created = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 24);
  final tomorrow = DateTime.utc(2026, 11, 25);
  const settings = PlannerSettings();

  Client client(String id) => Client(id: id, name: id, createdAt: created, updatedAt: created);
  Equipment dueIn(String clientId, int? days) => Equipment(
    id: 'e$clientId',
    clientId: clientId,
    serviceTypeId: 's1',
    nextDueAt: days == null ? null : today.add(Duration(days: days)),
    createdAt: created,
    updatedAt: created,
  );
  Appointment booking(String clientId) => Appointment(
    id: 'b$clientId',
    clientId: clientId,
    startsAt: DateTime.utc(2026, 11, 26, 9),
    createdAt: created,
    updatedAt: created,
  );
  DayStop stop(String id, {AppointmentStatus status = AppointmentStatus.planned}) => DayStop(
    appointment: Appointment(
      id: id,
      clientId: 'c$id',
      startsAt: DateTime.utc(2026, 11, 24, 9),
      status: status,
      createdAt: created,
      updatedAt: created,
    ),
    client: client('c$id'),
  );
  List<DayPlan> week([Map<int, List<DayStop>> stops = const {}]) => [
    for (var i = 0; i < 7; i++) DayPlan.of(stops[i] ?? const [], settings),
  ];

  setUpAll(() {
    registerFallbackValue(DateTime(0));
    registerFallbackValue(<String>[]);
    registerFallbackValue(AppointmentStatus.planned);
  });

  late MockDayPlanService dayPlanService;
  late MockClientsService clientsService;
  late MockEquipmentService equipmentService;
  late MockCatalogService catalogService;
  late MockAppointmentsService appointmentsService;
  late StreamController<List<DayPlan>> days;
  late StreamController<List<Client>> clients;
  late StreamController<List<Equipment>> equipment;
  late StreamController<List<ServiceType>> serviceTypes;
  late StreamController<Map<String, Appointment>> bookings;
  late DateTime now;

  TodayCubit build() => TodayCubit(
    dayPlanService,
    clientsService,
    equipmentService,
    catalogService,
    appointmentsService,
    now: () => now,
  );

  /// Fills the four streams other than the plans.
  void addRest({
    List<Client> clientList = const [],
    List<Equipment> equipmentList = const [],
    Map<String, Appointment> bookingMap = const {},
  }) {
    clients.add(clientList);
    equipment.add(equipmentList);
    serviceTypes.add(const []);
    bookings.add(bookingMap);
  }

  setUp(() {
    now = DateTime(2026, 11, 24, 10);
    dayPlanService = MockDayPlanService();
    clientsService = MockClientsService();
    equipmentService = MockEquipmentService();
    catalogService = MockCatalogService();
    appointmentsService = MockAppointmentsService();
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    days = StreamController<List<DayPlan>>.broadcast();
    clients = StreamController<List<Client>>.broadcast();
    equipment = StreamController<List<Equipment>>.broadcast();
    serviceTypes = StreamController<List<ServiceType>>.broadcast();
    bookings = StreamController<Map<String, Appointment>>.broadcast();
    when(() => dayPlanService.watchDays(today, 7)).thenAnswer((_) => days.stream);
    when(clientsService.watchClients).thenAnswer((_) => clients.stream);
    when(equipmentService.watchAll).thenAnswer((_) => equipment.stream);
    when(catalogService.watchServiceTypes).thenAnswer((_) => serviceTypes.stream);
    when(appointmentsService.watchOpenBookings).thenAnswer((_) => bookings.stream);
    when(clientsService.locateClients).thenAnswer((_) async {});
  });

  tearDown(() async {
    await days.close();
    await clients.close();
    await equipment.close();
    await serviceTypes.close();
    await bookings.close();
  });

  test('initial state is loading', () {
    final cubit = build();
    expect(cubit.state, const TodayState());
    unawaited(cubit.close());
  });

  test('init locates the clients without waiting for it', () async {
    when(clientsService.locateClients).thenAnswer((_) => Completer<void>().future);
    final cubit = build()..init();
    addTearDown(cubit.close);
    addRest();
    days.add(week());
    await Future<void>.delayed(Duration.zero);

    verify(clientsService.locateClients).called(1);
    expect(cubit.state.isLoading, isFalse);
  });

  group('waits for all five streams', () {
    final feeds = <String, void Function()>{
      'plans': () => days.add(week()),
      'clients': () => clients.add(const []),
      'equipment': () => equipment.add(const []),
      'service types': () => serviceTypes.add(const []),
      'bookings': () => bookings.add(const {}),
    };
    for (final last in feeds.keys) {
      test('stays loading until the $last stream arrives', () async {
        final cubit = build()..init();
        addTearDown(cubit.close);
        for (final MapEntry(:key, :value) in feeds.entries) {
          if (key != last) value();
        }
        await Future<void>.delayed(Duration.zero);
        expect(cubit.state.isLoading, isTrue);

        feeds[last]!();
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.isLoading, isFalse);
      });
    }
  });

  blocTest<TodayCubit, TodayState>(
    'dates the days from today by index',
    build: build,
    act: (cubit) async {
      cubit.init();
      addRest();
      await Future<void>.delayed(Duration.zero);
      // Four of five streams in: still loading.
      expect(cubit.state.isLoading, isTrue);
      days.add(week());
    },
    expect: () => [
      isA<TodayState>()
          .having((s) => s.isLoading, 'isLoading', isFalse)
          .having((s) => s.days.length, 'days', 7)
          .having((s) => s.days.first.day, 'first day', today)
          .having((s) => s.days.first.isToday, 'first is today', isTrue)
          .having((s) => s.days[1].day, 'second day', tomorrow)
          .having((s) => s.days[1].isToday, 'second is today', isFalse)
          .having((s) => s.selected, 'selected', 0),
    ],
  );

  blocTest<TodayCubit, TodayState>(
    'counts live overdue clients without an open booking for the banner',
    build: build,
    act: (cubit) {
      cubit.init();
      days.add(week());
      addRest(
        // 'gone' is soft-deleted: watchClients leaves it out, its equipment stays.
        clientList: [client('late'), client('booked'), client('due'), client('none')],
        equipmentList: [
          dueIn('late', -3),
          dueIn('booked', -10),
          dueIn('due', 0),
          dueIn('none', null),
          dueIn('gone', -5),
        ],
        bookingMap: {'booked': booking('booked')},
      );
    },
    expect: () => [isA<TodayState>().having((s) => s.overdueUnbooked, 'overdueUnbooked', 1)],
  );

  blocTest<TodayCubit, TodayState>(
    'the next stop is shown only today, and today is all done when nothing is planned',
    build: build,
    act: (cubit) async {
      cubit.init();
      addRest();
      days.add(
        week({
          0: [stop('a', status: AppointmentStatus.done), stop('b')],
          1: [stop('c')],
        }),
      );
      await Future<void>.delayed(Duration.zero);
      days.add(
        week({
          0: [
            stop('a', status: AppointmentStatus.done),
            stop('b', status: AppointmentStatus.noShow),
          ],
        }),
      );
    },
    expect: () => [
      isA<TodayState>()
          .having((s) => s.days[0].nextStop?.appointmentId, 'today next', 'b')
          .having((s) => s.days[0].doneCount, 'done', 1)
          .having((s) => s.days[1].nextStop, 'tomorrow next', isNull),
      isA<TodayState>()
          .having((s) => s.days[0].nextStop, 'today next', isNull)
          .having((s) => s.days[0].isAllDone, 'all done', isTrue),
    ],
  );

  blocTest<TodayCubit, TodayState>(
    'selectDay changes the selection only, and ignores an index off the strip',
    build: build,
    act: (cubit) async {
      cubit.init();
      addRest();
      days.add(week());
      await Future<void>.delayed(Duration.zero);
      cubit
        ..selectDay(3)
        ..selectDay(7)
        ..selectDay(-1);
    },
    skip: 1,
    expect: () => [isA<TodayState>().having((s) => s.selected, 'selected', 3)],
    verify: (_) {
      verifyNever(() => dayPlanService.optimiseDay(any()));
      verifyNever(() => dayPlanService.reorder(any(), any()));
    },
  );

  test('optimise writes the selected day and signals RouteOptimised', () async {
    when(() => dayPlanService.optimiseDay(tomorrow)).thenAnswer((_) async {});
    final cubit = build()..init();
    addTearDown(cubit.close);
    final signals = <TodaySignal>[];
    final sub = cubit.signalStream.listen(signals.add);
    addTearDown(sub.cancel);
    addRest();
    days.add(week());
    await Future<void>.delayed(Duration.zero);

    cubit.selectDay(1);
    await cubit.optimise();
    await Future<void>.delayed(Duration.zero);

    verify(() => dayPlanService.optimiseDay(tomorrow)).called(1);
    expect(signals, [const RouteOptimised()]);
  });

  test('a failing optimise goes to the error channel and signals nothing', () async {
    when(
      () => dayPlanService.optimiseDay(today),
    ).thenThrow(const AppointmentNotFoundException('x'));
    final cubit = build()..init();
    addTearDown(cubit.close);
    final errors = <Object>[];
    final signals = <TodaySignal>[];
    final errorSub = cubit.errorStream.listen(errors.add);
    final signalSub = cubit.signalStream.listen(signals.add);
    addTearDown(errorSub.cancel);
    addTearDown(signalSub.cancel);

    await cubit.optimise();
    await Future<void>.delayed(Duration.zero);

    expect(errors.single, isA<LocalizedException>());
    expect(signals, isEmpty);
  });

  group('moveStop', () {
    final abc = week({
      1: [stop('a'), stop('b'), stop('c')],
    });
    List<String> shown(TodayCubit cubit) => [
      for (final stop in cubit.state.days[1].stops) stop.appointmentId,
    ];

    /// The cubit on tomorrow, with `a, b, c` loaded.
    Future<TodayCubit> loaded() async {
      final cubit = build()..init();
      addTearDown(cubit.close);
      addRest();
      days.add(abc);
      await Future<void>.delayed(Duration.zero);
      cubit.selectDay(1);
      return cubit;
    }

    test('shows the new order before the write completes, then sends all of it', () async {
      final write = Completer<void>();
      when(() => dayPlanService.reorder(any(), any())).thenAnswer((_) => write.future);
      final cubit = await loaded();

      final move = cubit.moveStop('a', 1);

      expect(shown(cubit), ['b', 'a', 'c']);
      verify(() => dayPlanService.reorder(tomorrow, ['b', 'a', 'c'])).called(1);
      write.complete();
      await move;
      expect(shown(cubit), ['b', 'a', 'c']);
    });

    test('a drop past the end of a list that shrank meanwhile goes last', () async {
      when(() => dayPlanService.reorder(any(), any())).thenAnswer((_) async {});
      final cubit = await loaded();
      // A sync cancels c after the drag started on three rows.
      days.add([...abc]..[1] = DayPlan.of([stop('a'), stop('b')], settings));
      await Future<void>.delayed(Duration.zero);

      await cubit.moveStop('a', 2);

      expect(shown(cubit), ['b', 'a']);
      verify(() => dayPlanService.reorder(tomorrow, ['b', 'a'])).called(1);
    });

    test('ignores an unknown id', () async {
      final cubit = await loaded();
      final before = cubit.state;

      await cubit.moveStop('x', 0);

      expect(cubit.state, before);
      verifyNever(() => dayPlanService.reorder(any(), any()));
    });

    test('does nothing before the week arrives', () async {
      final cubit = build()..init();
      addTearDown(cubit.close);

      await cubit.moveStop('a', 1);

      expect(cubit.state, const TodayState());
      verifyNever(() => dayPlanService.reorder(any(), any()));
    });

    test('a failing write puts the old order back and goes to the error channel', () async {
      when(
        () => dayPlanService.reorder(any(), any()),
      ).thenAnswer((_) async => throw const AppointmentNotFoundException('a'));
      final cubit = await loaded();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      await cubit.moveStop('a', 2);
      await Future<void>.delayed(Duration.zero);

      expect(shown(cubit), ['a', 'b', 'c']);
      expect(errors.single, isA<LocalizedException>());
    });

    test('a failing write keeps a database emission that arrived meanwhile', () async {
      final write = Completer<void>();
      when(() => dayPlanService.reorder(any(), any())).thenAnswer((_) => write.future);
      final cubit = await loaded();
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      final move = cubit.moveStop('a', 2);
      // As stored, not re-sorted: the order another device wrote.
      days.add(
        [...abc]..[1] = DayPlan(stops: [stop('c'), stop('b'), stop('a')], settings: settings),
      );
      await Future<void>.delayed(Duration.zero);
      write.completeError(const AppointmentNotFoundException('a'));
      await move;
      await Future<void>.delayed(Duration.zero);

      expect(shown(cubit), ['c', 'b', 'a']);
      expect(errors.single, isA<LocalizedException>());
    });
  });

  group('no-show', () {
    test('markNoShow writes no-show and signals the stop', () async {
      when(
        () => appointmentsService.setStatus('a', AppointmentStatus.noShow),
      ).thenAnswer((_) async {});
      final cubit = build();
      addTearDown(cubit.close);
      final signals = <TodaySignal>[];
      final sub = cubit.signalStream.listen(signals.add);
      addTearDown(sub.cancel);

      await cubit.markNoShow('a');
      await Future<void>.delayed(Duration.zero);

      verify(() => appointmentsService.setStatus('a', AppointmentStatus.noShow)).called(1);
      expect(signals, [const NoShowMarked('a')]);
    });

    test('after two marks, the first undo plans the first stop again', () async {
      when(() => appointmentsService.setStatus(any(), any())).thenAnswer((_) async {});
      final cubit = build();
      addTearDown(cubit.close);

      await cubit.markNoShow('a');
      await cubit.markNoShow('b');
      await cubit.undoNoShow('a');

      verify(() => appointmentsService.setStatus('a', AppointmentStatus.planned)).called(1);
      verifyNever(() => appointmentsService.setStatus('b', AppointmentStatus.planned));
    });

    test('a failing mark goes to the error channel and signals nothing', () async {
      when(
        () => appointmentsService.setStatus('x', AppointmentStatus.noShow),
      ).thenThrow(const AppointmentNotFoundException('x'));
      final cubit = build();
      addTearDown(cubit.close);
      final errors = <Object>[];
      final signals = <TodaySignal>[];
      final errorSub = cubit.errorStream.listen(errors.add);
      final signalSub = cubit.signalStream.listen(signals.add);
      addTearDown(errorSub.cancel);
      addTearDown(signalSub.cancel);

      await cubit.markNoShow('x');
      await Future<void>.delayed(Duration.zero);

      expect(errors.single, isA<LocalizedException>());
      expect(signals, isEmpty);
    });

    test('a failing undo goes to the error channel', () async {
      when(
        () => appointmentsService.setStatus('x', AppointmentStatus.planned),
      ).thenThrow(const AppointmentNotFoundException('x'));
      final cubit = build();
      addTearDown(cubit.close);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);

      await cubit.undoNoShow('x');
      await Future<void>.delayed(Duration.zero);

      expect(errors.single, isA<LocalizedException>());
    });
  });

  test('restoreClient undoes a delete through the service', () async {
    when(() => clientsService.restoreClient('a')).thenAnswer((_) async {});
    final cubit = build();

    await cubit.restoreClient('a');

    verify(() => clientsService.restoreClient('a')).called(1);
    await cubit.close();
  });

  test('a failing restore goes to the error channel', () async {
    when(
      () => clientsService.restoreClient('x'),
    ).thenThrow(const ClientNotFoundException('x'));
    final cubit = build();
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);

    await cubit.restoreClient('x');
    await Future<void>.delayed(Duration.zero);

    expect(errors.single, isA<LocalizedClientNotFoundException>());
    await sub.cancel();
    await cubit.close();
  });

  test('a failing stream stops the spinner and goes to the error channel', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);
    addTearDown(sub.cancel);

    days.addError(const AppointmentNotFoundException('x'));
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, const TodayState(isLoading: false));
    expect(errors.single, isA<LocalizedException>());
  });

  group('refreshDay', () {
    late StreamController<List<DayPlan>> nextDays;

    setUp(() {
      nextDays = StreamController<List<DayPlan>>.broadcast();
      when(() => dayPlanService.watchDays(tomorrow, 7)).thenAnswer((_) => nextDays.stream);
    });

    tearDown(() => nextDays.close());

    test('does nothing on the same day', () async {
      final cubit = build()..init();
      addTearDown(cubit.close);
      addRest();
      days.add(week());
      await Future<void>.delayed(Duration.zero);
      cubit.selectDay(2);

      now = DateTime(2026, 11, 24, 23, 59);
      cubit.refreshDay();

      verify(() => dayPlanService.watchDays(today, 7)).called(1);
      verifyNever(() => dayPlanService.watchDays(tomorrow, 7));
      expect(cubit.state.selected, 2);
      // Once from init, once from the resume.
      verify(clientsService.locateClients).called(2);
    });

    test('after midnight watches the week from the new today and selects it', () async {
      final cubit = build()..init();
      addTearDown(cubit.close);
      addRest();
      days.add(week());
      await Future<void>.delayed(Duration.zero);
      cubit.selectDay(2);

      now = DateTime(2026, 11, 25, 6);
      cubit.refreshDay();
      expect(cubit.state.selected, 0);
      // Yesterday's week doesn't stay on screen as today's.
      expect(cubit.state.days, isEmpty);
      expect(cubit.state.isLoading, isTrue);
      nextDays.add(
        week({
          0: [stop('new')],
        }),
      );
      await Future<void>.delayed(Duration.zero);
      // Added last, so a leaked old subscription would win.
      days.add(
        week({
          0: [stop('old')],
        }),
      );
      await Future<void>.delayed(Duration.zero);

      verify(() => dayPlanService.watchDays(tomorrow, 7)).called(1);
      verify(clientsService.locateClients).called(2);
      expect(cubit.state.days.first.day, tomorrow);
      expect(cubit.state.days.first.isToday, isTrue);
      expect(cubit.state.days.first.nextStop?.appointmentId, 'new');
    });
  });
}
