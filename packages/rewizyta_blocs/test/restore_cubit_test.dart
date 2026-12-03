import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockSyncService() extends Mock implements SyncService;

class MockAuthService() extends Mock implements AuthService;

void main() {
  late MockSyncService syncService;
  late MockAuthService authService;
  late StreamController<SyncStatus> statuses;

  setUp(() {
    syncService = MockSyncService();
    authService = MockAuthService();
    statuses = StreamController<SyncStatus>.broadcast();
    when(() => syncService.status).thenReturn(const SyncStatus());
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
    when(syncService.sync).thenAnswer((_) async {});
    when(syncService.wipeOtherAccount).thenAnswer((_) async {});
    when(authService.signOut).thenAnswer((_) async {});
  });

  tearDown(() => statuses.close());

  RestoreCubit build() => RestoreCubit(syncService, authService);

  test('starts running before the first run reports', () {
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state, const RestoreRunning());
  });

  test('starts from a failure the service already reported', () {
    when(() => syncService.status).thenReturn(const SyncStatus(lastError: SyncFailure.offline));
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state, const RestoreFailed(SyncFailure.offline));
  });

  blocTest<RestoreCubit, RestoreState>(
    'a background run keeps the question steady; after "Usuń i kontynuuj" it shows progress',
    build: build,
    seed: () => const RestoreOtherAccount(2),
    act: (cubit) async {
      cubit.init();
      statuses.add(const SyncStatus(lastError: SyncFailure.otherAccount, isSyncing: true));
      await pumpEventQueue();
      await cubit.wipeOtherAccount();
      statuses.add(const SyncStatus(lastError: SyncFailure.otherAccount, isSyncing: true));
    },
    expect: () => const [RestoreRunning()],
  );

  blocTest<RestoreCubit, RestoreState>(
    'a wipe that fails on the phone shows the failure, with its retry',
    build: build,
    seed: () => const RestoreOtherAccount(2),
    act: (cubit) async {
      cubit.init();
      await cubit.wipeOtherAccount();
      statuses
        ..add(const SyncStatus(lastError: SyncFailure.otherAccount, isSyncing: true))
        ..add(const SyncStatus(lastError: SyncFailure.local));
    },
    expect: () => const [RestoreRunning(), RestoreFailed(SyncFailure.local)],
  );

  blocTest<RestoreCubit, RestoreState>(
    'follows the sync: a failure, a retry running, the confirmation',
    build: build,
    act: (cubit) {
      cubit.init();
      statuses
        ..add(const SyncStatus(lastError: SyncFailure.offline))
        ..add(const SyncStatus(lastError: SyncFailure.offline, isSyncing: true))
        ..add(const SyncStatus(lastError: SyncFailure.server))
        ..add(const SyncStatus(lastError: SyncFailure.otherAccount, pendingCount: 3));
    },
    expect: () => const [
      RestoreFailed(SyncFailure.offline),
      RestoreRunning(),
      RestoreFailed(SyncFailure.server),
      RestoreOtherAccount(3),
    ],
  );

  blocTest<RestoreCubit, RestoreState>(
    'retry runs the sync after a failure',
    build: build,
    seed: () => const RestoreFailed(SyncFailure.offline),
    act: (cubit) => cubit.retry(),
    verify: (_) => verify(syncService.sync).called(1),
  );

  blocTest<RestoreCubit, RestoreState>(
    'retry does nothing while running',
    build: build,
    act: (cubit) => cubit.retry(),
    expect: () => const <RestoreState>[],
    verify: (_) => verifyNever(syncService.sync),
  );

  blocTest<RestoreCubit, RestoreState>(
    'retry does nothing while the confirmation shows (a resume never flickers it)',
    build: build,
    seed: () => const RestoreOtherAccount(2),
    act: (cubit) => cubit.retry(),
    expect: () => const <RestoreState>[],
    verify: (_) => verifyNever(syncService.sync),
  );

  blocTest<RestoreCubit, RestoreState>(
    '"Usuń i kontynuuj" discards the other account through the service',
    build: build,
    seed: () => const RestoreOtherAccount(2),
    act: (cubit) => cubit.wipeOtherAccount(),
    verify: (_) => verify(syncService.wipeOtherAccount).called(1),
  );

  blocTest<RestoreCubit, RestoreState>(
    '"Wyloguj" signs out',
    build: build,
    act: (cubit) => cubit.signOut(),
    verify: (_) => verify(authService.signOut).called(1),
  );
}
