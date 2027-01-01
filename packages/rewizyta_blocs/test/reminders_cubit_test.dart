import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockProfileService() extends Mock implements ProfileService;

class MockClientsService() extends Mock implements ClientsService;

class MockEquipmentService() extends Mock implements EquipmentService;

class MockAppointmentsService() extends Mock implements AppointmentsService;

class MockRemindersService() extends Mock implements RemindersService;

void main() {
  final stamp = DateTime.utc(2026);

  Profile profile({bool enabled = true, DateTime? paidUntil}) => Profile(
    userId: 'u1',
    businessName: 'Kominy Nowak',
    phone: '+48601234567',
    smsTemplate: 'Przegląd {firma}',
    reminderOffsetsDays: const [14, 3],
    remindersEnabled: enabled,
    paidUntil: paidUntil ?? DateTime.utc(2026, 12, 31),
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 6,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: stamp,
    updatedAt: stamp,
  );

  late MockProfileService service;
  late StreamController<Profile?> profiles;

  late MockClientsService clientsService;
  late MockEquipmentService equipmentService;
  late MockAppointmentsService appointmentsService;
  late MockRemindersService remindersService;
  late StreamController<List<Client>> clients;
  late StreamController<List<Equipment>> equipment;
  late StreamController<Map<String, Appointment>> bookings;
  late StreamController<List<Reminder>> reminders;

  /// Sent on day 6 and 17 after 4.11, to a client with both.
  final client = Client(
    id: 'c',
    name: 'Jan',
    phone: '+48601234567',
    createdAt: stamp,
    updatedAt: stamp,
  );
  final piece = Equipment(
    id: 'e',
    clientId: 'c',
    serviceTypeId: 's',
    nextDueAt: DateTime.utc(2026, 11, 24),
    createdAt: stamp,
    updatedAt: stamp,
  );

  /// With [lists] the four list streams have answered, with nothing in them.
  Future<RemindersCubit> started({DateTime? now, bool lists = true}) async {
    final cubit = RemindersCubit(
      clientsService,
      equipmentService,
      appointmentsService,
      remindersService,
      service,
      now: () => now ?? DateTime(2026, 11, 4, 12),
    )..init();
    addTearDown(cubit.close);
    if (lists) {
      clients.add(const []);
      equipment.add(const []);
      bookings.add(const {});
      reminders.add(const []);
      await pumpEventQueue();
    }
    return cubit;
  }

  Future<void> emitProfile(Profile? value) async {
    profiles.add(value);
    await pumpEventQueue();
  }

  List<Object> errorsOf(RemindersCubit cubit) {
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);
    addTearDown(sub.cancel);
    return errors;
  }

  setUp(() {
    service = MockProfileService();
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    profiles = StreamController<Profile?>.broadcast();
    when(service.watch).thenAnswer((_) => profiles.stream);
    clientsService = MockClientsService();
    equipmentService = MockEquipmentService();
    appointmentsService = MockAppointmentsService();
    remindersService = MockRemindersService();
    clients = StreamController.broadcast();
    equipment = StreamController.broadcast();
    bookings = StreamController.broadcast();
    reminders = StreamController.broadcast();
    when(clientsService.watchClients).thenAnswer((_) => clients.stream);
    when(equipmentService.watchAll).thenAnswer((_) => equipment.stream);
    when(appointmentsService.watchOpenBookings).thenAnswer((_) => bookings.stream);
    when(remindersService.watchAll).thenAnswer((_) => reminders.stream);
  });

  tearDown(() async {
    await profiles.close();
    await clients.close();
    await equipment.close();
    await bookings.close();
    await reminders.close();
  });

  test('S236: loading until the profile stream answers', () async {
    final cubit = await started();

    expect(cubit.state, const RemindersState());
    expect(cubit.state.screen, RemindersScreen.loading);
  });

  test('S236: no profile, then one that arrives later', () async {
    final cubit = await started();

    await emitProfile(null);
    expect(cubit.state.screen, RemindersScreen.noProfile);
    expect(cubit.state.settings, isNull);

    await emitProfile(profile());
    expect(cubit.state.screen, RemindersScreen.ready);
    expect(cubit.state.settings?.status, RemindersStatus.active);
  });

  test('S236: a changed profile changes the state', () async {
    final cubit = await started();
    await emitProfile(profile());

    await emitProfile(profile(enabled: false));

    expect(cubit.state.settings?.status, RemindersStatus.off);
  });

  test('today is the local calendar day, also just after midnight', () async {
    final cubit = await started(now: DateTime(2026, 12, 31, 0, 30));

    await emitProfile(profile(paidUntil: DateTime.utc(2026, 12, 30)));
    expect(cubit.state.settings?.status, RemindersStatus.periodEnded);

    await emitProfile(profile(paidUntil: DateTime.utc(2026, 12, 31)));
    expect(cubit.state.settings?.status, RemindersStatus.active);
  });

  // In a zone east of UTC, noon is after the UTC midnight of `paidUntil`: fails
  // without `calendarDay`.
  test('the last paid day still counts at local noon', () async {
    final cubit = await started(now: DateTime(2026, 12, 31, 12));

    await emitProfile(profile(paidUntil: DateTime.utc(2026, 12, 31)));

    expect(cubit.state.settings?.status, RemindersStatus.active);
  });

  test('S236: a failed read before the first data fails the screen', () async {
    final cubit = await started();
    final errors = errorsOf(cubit);

    profiles.addError(Exception('boom'));
    await pumpEventQueue();

    expect(cubit.state.screen, RemindersScreen.failed);
    expect(errors, hasLength(1));
  });

  test('S236: a failed read after data keeps the screen', () async {
    final cubit = await started();
    await emitProfile(profile());
    final before = cubit.state;
    final errors = errorsOf(cubit);

    profiles.addError(Exception('boom'));
    await pumpEventQueue();

    expect(cubit.state, before);
    expect(errors, hasLength(1));
  });

  test('a failed read after the answer of no profile keeps the note', () async {
    final cubit = await started();
    await emitProfile(null);

    profiles.addError(Exception('boom'));
    await pumpEventQueue();

    expect(cubit.state.screen, RemindersScreen.noProfile);
  });

  test('S237: the switch value comes from the stream, not from the call', () async {
    when(() => service.setRemindersEnabled(enabled: false)).thenAnswer((_) async {});
    final cubit = await started();
    await emitProfile(profile());

    await cubit.setEnabled(enabled: false);

    expect(cubit.state.settings?.isOn, isTrue);
    expect(cubit.state.isSaving, isFalse);
    verify(() => service.setRemindersEnabled(enabled: false)).called(1);

    await emitProfile(profile(enabled: false));
    expect(cubit.state.settings?.isOn, isFalse);
  });

  test('S237: a second call while the first runs does not reach the service', () async {
    final write = Completer<void>();
    when(() => service.setRemindersEnabled(enabled: false)).thenAnswer((_) => write.future);
    final cubit = await started();
    await emitProfile(profile());
    final errors = errorsOf(cubit);

    final first = cubit.setEnabled(enabled: false);
    expect(cubit.state.isSaving, isTrue);
    await cubit.setEnabled(enabled: true);

    // Neither new data nor a failed read ends the write.
    await emitProfile(profile(enabled: false));
    profiles.addError(Exception('boom'));
    await pumpEventQueue();
    expect(cubit.state.isSaving, isTrue);
    expect(cubit.state.settings, isNotNull);
    expect(errors, hasLength(1));

    write.complete();
    await first;

    expect(cubit.state.isSaving, isFalse);
    verify(() => service.setRemindersEnabled(enabled: false)).called(1);
    verifyNever(() => service.setRemindersEnabled(enabled: true));
  });

  test('S237: after a failed call the next one reaches the service', () async {
    when(
      () => service.setRemindersEnabled(enabled: false),
    ).thenAnswer((_) async => throw const ProfileNotFoundException());
    final cubit = await started();
    await emitProfile(profile());
    final errors = errorsOf(cubit);

    await cubit.setEnabled(enabled: false);
    await pumpEventQueue();

    expect(errors, [const LocalizedProfileNotFoundException()]);
    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.settings?.isOn, isTrue);

    await cubit.setEnabled(enabled: false);

    verify(() => service.setRemindersEnabled(enabled: false)).called(2);
  });

  test('a write that ends after close emits nothing', () async {
    final write = Completer<void>();
    when(() => service.setRemindersEnabled(enabled: false)).thenAnswer((_) => write.future);
    final cubit = await started();
    final call = cubit.setEnabled(enabled: false);

    await cubit.close();
    write.complete();

    await expectLater(call, completes);
  });

  Future<void> answerLists({Map<String, Appointment> booked = const {}}) async {
    clients.add([client]);
    equipment.add([piece]);
    bookings.add(booked);
    reminders.add(const []);
    await pumpEventQueue();
  }

  test('S246: nothing before every stream answered', () async {
    final cubit = await started(lists: false);
    await emitProfile(profile());
    expect(cubit.state, const RemindersState());

    clients.add([client]);
    equipment.add([piece]);
    bookings.add(const {});
    await pumpEventQueue();
    expect(cubit.state, const RemindersState());

    reminders.add(const []);
    await pumpEventQueue();
    expect(cubit.state.screen, RemindersScreen.ready);
    expect(cubit.state.upcoming.map((i) => i.day), [
      DateTime(2026, 11, 10),
      DateTime(2026, 11, 21),
    ]);
  });

  test('S246: no profile does not wait for the lists', () async {
    final cubit = await started(lists: false);

    await emitProfile(null);

    expect(cubit.state.screen, RemindersScreen.noProfile);
  });

  test('S465: a client with reminders turned off leaves the upcoming list', () async {
    final cubit = await started(lists: false);
    await emitProfile(profile());
    await answerLists();
    expect(cubit.state.upcoming, hasLength(2));

    clients.add([client.copyWith(remindersEnabled: false)]);
    await pumpEventQueue();

    expect(cubit.state.upcoming, isEmpty);
  });

  test('S246: a new booking removes a row', () async {
    final cubit = await started(lists: false);
    await emitProfile(profile());
    await answerLists();
    expect(cubit.state.upcoming, hasLength(2));

    bookings.add({
      'c': Appointment(
        id: 'a',
        clientId: 'c',
        startsAt: DateTime(2026, 11, 15, 9).toUtc(),
        createdAt: stamp,
        updatedAt: stamp,
      ),
    });
    await pumpEventQueue();

    // Booked on the 15th: no SMS on the 10th, the one of the 21st still goes.
    expect(cubit.state.upcoming.map((i) => i.day), [DateTime(2026, 11, 21)]);
  });

  test('S246: a failed list before the first data fails, and stays failed', () async {
    final cubit = await started(lists: false);
    final errors = errorsOf(cubit);
    await emitProfile(profile());

    equipment.addError(Exception('boom'));
    await pumpEventQueue();
    expect(cubit.state.screen, RemindersScreen.failed);

    clients.add([client]);
    await pumpEventQueue();
    expect(cubit.state.screen, RemindersScreen.failed);
    expect(errors, hasLength(1));
  });

  test('S246: a profile that arrives after a failed list is no spinner', () async {
    final cubit = await started(lists: false);
    await emitProfile(null);

    bookings.addError(Exception('boom'));
    await pumpEventQueue();
    expect(cubit.state.screen, RemindersScreen.noProfile);

    await emitProfile(profile());
    expect(cubit.state.screen, RemindersScreen.failed);
  });

  test('S246: a failed list after the first data keeps the rows', () async {
    final cubit = await started(lists: false);
    await emitProfile(profile());
    await answerLists();
    final before = cubit.state;

    reminders.addError(Exception('boom'));
    await pumpEventQueue();

    expect(cubit.state, before);
  });

  test('S246: a list that changes while the switch saves keeps isSaving', () async {
    final write = Completer<void>();
    when(() => service.setRemindersEnabled(enabled: false)).thenAnswer((_) => write.future);
    final cubit = await started(lists: false);
    await emitProfile(profile());
    await answerLists();

    final call = cubit.setEnabled(enabled: false);
    clients.add(const []);
    await pumpEventQueue();

    expect(cubit.state.upcoming, isEmpty);
    expect(cubit.state.isSaving, isTrue);
    write.complete();
    await call;
    expect(cubit.state.isSaving, isFalse);
  });

  test('the undo restores the client, and a failure is reported', () async {
    when(() => clientsService.restoreClient('c')).thenAnswer((_) async {});
    when(
      () => clientsService.restoreClient('x'),
    ).thenAnswer((_) async => throw const ClientNotFoundException('x'));
    final cubit = await started();
    final errors = errorsOf(cubit);

    await cubit.restoreClient('c');
    await cubit.restoreClient('x');
    await pumpEventQueue();

    verify(() => clientsService.restoreClient('c')).called(1);
    expect(errors, hasLength(1));
  });
}
