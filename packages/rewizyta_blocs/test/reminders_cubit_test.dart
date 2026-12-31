import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockProfileService() extends Mock implements ProfileService;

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

  Future<RemindersCubit> started({DateTime? now}) async {
    final cubit = RemindersCubit(service, now: () => now ?? DateTime(2026, 11, 4, 12))..init();
    addTearDown(cubit.close);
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
  });

  tearDown(() => profiles.close());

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
}
