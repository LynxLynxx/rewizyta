import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockSyncService() extends Mock implements SyncService;

void main() {
  late MockSyncService syncService;
  late StreamController<SyncStatus> statuses;

  setUp(() {
    syncService = MockSyncService();
    statuses = StreamController<SyncStatus>.broadcast();
    when(() => syncService.status).thenReturn(const SyncStatus());
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
  });

  tearDown(() => statuses.close());

  ConnectionCubit build() => ConnectionCubit(syncService);

  test('starts from what the sync already knows', () {
    when(
      () => syncService.status,
    ).thenReturn(const SyncStatus(isOnline: false, pendingCount: 2));
    final cubit = build();
    addTearDown(cubit.close);

    expect(
      cubit.state,
      const AppConnectionState(banner: ConnectionBanner.offline, pendingCount: 2),
    );
  });

  blocTest<ConnectionCubit, AppConnectionState>(
    'follows the connection and the outbox, and nothing else in the status',
    build: build,
    act: (cubit) {
      cubit.init();
      statuses
        ..add(const SyncStatus(isOnline: false))
        ..add(const SyncStatus(isOnline: false, isSyncing: true))
        ..add(const SyncStatus(isOnline: false, pendingCount: 1))
        ..add(const SyncStatus(pendingCount: 1))
        ..add(const SyncStatus());
    },
    expect: () => const [
      AppConnectionState(banner: ConnectionBanner.offline),
      AppConnectionState(banner: ConnectionBanner.offline, pendingCount: 1),
      AppConnectionState(pendingCount: 1),
      AppConnectionState(),
    ],
  );

  blocTest<ConnectionCubit, AppConnectionState>(
    'S453: a refused change shows only with a connection',
    build: build,
    act: (cubit) {
      cubit.init();
      statuses
        ..add(const SyncStatus(hasRefusedChanges: true))
        ..add(const SyncStatus(isOnline: false, hasRefusedChanges: true))
        ..add(const SyncStatus(hasRefusedChanges: true))
        ..add(const SyncStatus());
    },
    expect: () => const [
      AppConnectionState(banner: ConnectionBanner.refused),
      AppConnectionState(banner: ConnectionBanner.offline),
      AppConnectionState(banner: ConnectionBanner.refused),
      AppConnectionState(),
    ],
  );
}
