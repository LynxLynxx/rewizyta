import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockClientsService() extends Mock implements ClientsService;

class MockEquipmentService() extends Mock implements EquipmentService;

class MockCatalogService() extends Mock implements CatalogService;

class MockAppointmentsService() extends Mock implements AppointmentsService;

class MockRemindersService() extends Mock implements RemindersService;

class MockProfileService() extends Mock implements ProfileService;

void main() {
  final now = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 4);

  Client client(String id, String name) =>
      Client(id: id, name: name, createdAt: now, updatedAt: now);
  Equipment dueIn(String clientId, int days) => Equipment(
    id: 'e$clientId',
    clientId: clientId,
    serviceTypeId: 's1',
    nextDueAt: today.add(Duration(days: days)),
    createdAt: now,
    updatedAt: now,
  );
  Appointment booking(String clientId, DateTime startsAt) => Appointment(
    id: 'a$clientId',
    clientId: clientId,
    startsAt: startsAt,
    createdAt: now,
    updatedAt: now,
  );

  Reminder reminder(String clientId, ReminderStatus status, int days) => Reminder(
    id: 'r$clientId',
    clientId: clientId,
    kind: ReminderKind.due,
    status: status,
    dueOn: today.add(Duration(days: days)),
    sendAt: today,
    phone: '+48601234567',
    body: 'Test',
    createdAt: now,
    updatedAt: now,
  );
  Profile profile({
    bool enabled = true,
    String? businessName = 'Kominy',
    String? phone = '+48601234567',
    DateTime? paidUntil,
  }) => Profile(
    userId: 'u1',
    businessName: businessName,
    phone: phone,
    remindersEnabled: enabled,
    paidUntil: paidUntil,
    smsTemplate: 'Test',
    reminderOffsetsDays: const [14],
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 6,
    slotMinutes: 60,
    travelSpeedKmh: 50,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: now,
    updatedAt: now,
  );

  late MockClientsService clientsService;
  late MockRemindersService remindersService;
  late MockProfileService profileService;
  late StreamController<List<Reminder>> reminders;
  late StreamController<Profile?> profiles;
  late MockEquipmentService equipmentService;
  late MockCatalogService catalogService;
  late MockAppointmentsService appointmentsService;
  late StreamController<List<Client>> clients;
  late StreamController<List<Equipment>> equipment;
  late StreamController<List<ServiceType>> serviceTypes;
  late StreamController<Map<String, Appointment>> bookings;

  DueCubit build() => DueCubit(
    clientsService,
    equipmentService,
    catalogService,
    appointmentsService,
    remindersService,
    profileService,
    now: () => today,
  );

  setUp(() {
    clientsService = MockClientsService();
    equipmentService = MockEquipmentService();
    catalogService = MockCatalogService();
    appointmentsService = MockAppointmentsService();
    remindersService = MockRemindersService();
    profileService = MockProfileService();
    reminders = StreamController<List<Reminder>>.broadcast();
    profiles = StreamController<Profile?>.broadcast();
    when(remindersService.watchAll).thenAnswer((_) => reminders.stream);
    when(profileService.watch).thenAnswer((_) => profiles.stream);
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    clients = StreamController<List<Client>>.broadcast();
    equipment = StreamController<List<Equipment>>.broadcast();
    serviceTypes = StreamController<List<ServiceType>>.broadcast();
    bookings = StreamController<Map<String, Appointment>>.broadcast();
    when(clientsService.watchClients).thenAnswer((_) => clients.stream);
    when(equipmentService.watchAll).thenAnswer((_) => equipment.stream);
    when(catalogService.watchServiceTypes).thenAnswer((_) => serviceTypes.stream);
    when(appointmentsService.watchOpenBookings).thenAnswer((_) => bookings.stream);
  });

  tearDown(() async {
    await clients.close();
    await equipment.close();
    await serviceTypes.close();
    await bookings.close();
    await reminders.close();
    await profiles.close();
  });

  test('initial state is loading', () {
    final cubit = build();
    expect(cubit.state, const DueState());
    expect(cubit.state.isEmpty, isFalse);
    unawaited(cubit.close());
  });

  blocTest<DueCubit, DueState>(
    'S170: waits for all six streams, then groups and orders the due clients',
    build: build,
    act: (cubit) async {
      cubit.init();
      clients.add([
        client('a', 'Anna'),
        client('b', 'Bartek'),
        client('c', 'Celina'),
        client('d', 'Dorota'),
        client('e', 'Edward'),
        client('f', 'Franek'),
      ]);
      equipment.add([
        dueIn('a', 30),
        dueIn('b', -3),
        dueIn('c', -10),
        dueIn('d', 0),
        dueIn('e', 61),
        dueIn('f', -3),
      ]);
      serviceTypes.add(const []);
      await Future<void>.delayed(Duration.zero);
      bookings.add(const {});
      reminders.add(const []);
      await Future<void>.delayed(Duration.zero);
      // Still loading: an early emit here would equal the final state, which
      // emit drops, so the expect list alone would not catch it.
      expect(cubit.state.status, ListStatus.loading);
      profiles.add(null);
    },
    expect: () => [
      isA<DueState>()
          .having((s) => s.status, 'status', ListStatus.ready)
          .having((s) => s.overdue.map((i) => i.name), 'overdue', ['Celina', 'Bartek', 'Franek'])
          .having((s) => s.upcoming.map((i) => i.name), 'upcoming', ['Dorota', 'Anna'])
          .having((s) => s.count, 'count', 5),
    ],
  );

  blocTest<DueCubit, DueState>(
    'is empty when nobody is due',
    build: build,
    act: (cubit) {
      cubit.init();
      clients.add([client('a', 'Anna')]);
      equipment.add(const []);
      serviceTypes.add(const []);
      bookings.add(const {});
      reminders.add(const []);
      profiles.add(null);
    },
    expect: () => [const DueState(status: ListStatus.ready)],
    verify: (cubit) => expect(cubit.state.isEmpty, isTrue),
  );

  blocTest<DueCubit, DueState>(
    "tags a row with its client's open booking, and a new booking re-tags it",
    build: build,
    act: (cubit) async {
      cubit.init();
      clients.add([client('a', 'Anna'), client('b', 'Bartek')]);
      equipment.add([dueIn('a', -3), dueIn('b', 5)]);
      serviceTypes.add(const []);
      reminders.add(const []);
      profiles.add(null);
      bookings.add({'a': booking('a', DateTime.utc(2026, 11, 5, 8))});
      await Future<void>.delayed(Duration.zero);
      bookings.add({'b': booking('b', DateTime.utc(2026, 11, 6, 9))});
    },
    expect: () => [
      isA<DueState>()
          .having((s) => s.overdue.single.bookingAt, 'Anna', DateTime.utc(2026, 11, 5, 8))
          .having((s) => s.upcoming.single.bookingAt, 'Bartek', isNull),
      isA<DueState>()
          .having((s) => s.overdue.single.bookingAt, 'Anna', isNull)
          .having((s) => s.upcoming.single.bookingAt, 'Bartek', DateTime.utc(2026, 11, 6, 9)),
    ],
  );

  blocTest<DueCubit, DueState>(
    'a failing stream stops the spinner and goes to the error channel',
    build: build,
    act: (cubit) {
      cubit.init();
      clients.addError(const ClientNotFoundException('x'));
    },
    expect: () => [const DueState(status: ListStatus.failed)],
  );

  test('a failing bookings stream goes to the error channel', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);
    addTearDown(sub.cancel);

    bookings.addError(const AppointmentNotFoundException('x'));
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, const DueState(status: ListStatus.failed));
    expect(cubit.state.isEmpty, isFalse);
    expect(errors.single, isA<LocalizedAppointmentNotFoundException>());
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

  test('close cancels the subscriptions', () async {
    final cubit = build()..init();
    await cubit.close();
    expect(clients.hasListener, isFalse);
    expect(equipment.hasListener, isFalse);
    expect(serviceTypes.hasListener, isFalse);
    expect(bookings.hasListener, isFalse);
    expect(reminders.hasListener, isFalse);
    expect(profiles.hasListener, isFalse);
  });

  blocTest<DueCubit, DueState>(
    'S170: a new or changed reminder changes the row',
    build: build,
    act: (cubit) async {
      cubit.init();
      clients.add([client('a', 'Anna')]);
      equipment.add([dueIn('a', -3)]);
      serviceTypes.add(const []);
      bookings.add(const {});
      profiles.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.status, ListStatus.loading);
      reminders.add(const []);
      await Future<void>.delayed(Duration.zero);
      reminders.add([reminder('a', ReminderStatus.pending, -3)]);
      await Future<void>.delayed(Duration.zero);
      reminders.add([reminder('a', ReminderStatus.delivered, -3)]);
    },
    expect: () => [
      for (final status in [null, SmsStatus.waiting, SmsStatus.delivered])
        isA<DueState>().having((s) => s.overdue.single.smsStatus, 'smsStatus', status),
    ],
  );

  group('S171: automatic reminders', () {
    // `paidUntil` is a local day here and `today` a UTC one.
    for (final (name, account, expected) in [
      ('on', profile(paidUntil: DateTime(2027)), AutoReminders.on),
      ('paid until today', profile(paidUntil: DateTime(2026, 11, 4)), AutoReminders.on),
      ('paid until yesterday', profile(paidUntil: DateTime(2026, 11, 3)), AutoReminders.unknown),
      ('no paidUntil', profile(), AutoReminders.unknown),
      (
        'no business name',
        profile(businessName: null, paidUntil: DateTime(2027)),
        AutoReminders.unknown,
      ),
      (
        'a blank business name',
        profile(businessName: '  ', paidUntil: DateTime(2027)),
        AutoReminders.unknown,
      ),
      ('no phone', profile(phone: null, paidUntil: DateTime(2027)), AutoReminders.unknown),
      ('switched off', profile(enabled: false, businessName: null), AutoReminders.off),
      ('no profile', null, AutoReminders.unknown),
    ]) {
      test(name, () async {
        final cubit = build()..init();
        addTearDown(cubit.close);

        clients.add(const []);
        equipment.add(const []);
        serviceTypes.add(const []);
        bookings.add(const {});
        reminders.add(const []);
        profiles.add(account);
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state.status, ListStatus.ready);
        expect(cubit.state.autoReminders, expected);
      });
    }
  });

  group('a failing stream and the data', () {
    late DueCubit cubit;
    late List<Object> errors;

    setUp(() {
      cubit = build()..init();
      errors = [];
      final sub = cubit.errorStream.listen(errors.add);
      addTearDown(sub.cancel);
      addTearDown(cubit.close);
    });

    Future<void> load() async {
      clients.add([client('a', 'Anna')]);
      equipment.add([dueIn('a', -3)]);
      serviceTypes.add(const []);
      bookings.add(const {});
      reminders.add([reminder('a', ReminderStatus.sent, -3)]);
      profiles.add(profile(paidUntil: today));
      await Future<void>.delayed(Duration.zero);
    }

    Future<void> fail() async {
      clients.addError(const ClientNotFoundException('x'));
      await Future<void>.delayed(Duration.zero);
    }

    test('an error after data keeps the rows', () async {
      await load();
      await fail();

      expect(cubit.state.status, ListStatus.ready);
      expect(cubit.state.count, 1);
      expect(errors, hasLength(1));
    });

    for (final (name, addError) in <(String, void Function())>[
      ('reminders', () => reminders.addError(const ClientNotFoundException('x'))),
      ('profile', () => profiles.addError(const ProfileNotFoundException())),
    ]) {
      test('S173: a failed read of the $name before the first list fails it', () async {
        addError();
        await Future<void>.delayed(Duration.zero);

        expect(cubit.state, const DueState(status: ListStatus.failed));
        expect(errors, hasLength(1));
      });

      test('S173: a failed read of the $name after the first list keeps it', () async {
        await load();
        final loaded = cubit.state;
        addError();
        await Future<void>.delayed(Duration.zero);

        expect(loaded.autoReminders, AutoReminders.on);
        expect(loaded.overdue.single.smsStatus, SmsStatus.sent);
        expect(cubit.state, loaded);
        expect(errors, hasLength(1));
      });
    }

    test('data after an error gives ready', () async {
      await fail();
      await load();

      expect(cubit.state.status, ListStatus.ready);
      expect(cubit.state.count, 1);
    });
  });
}
