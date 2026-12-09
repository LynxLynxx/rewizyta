import 'dart:async';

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
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    statuses = StreamController<SyncStatus>.broadcast();
    when(() => syncService.status).thenReturn(const SyncStatus(pendingCount: 2));
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
    when(authService.signOut).thenAnswer((_) async {});
  });

  tearDown(() => statuses.close());

  AccountCubit build() => AccountCubit(authService, syncService);

  test('starts from the outbox count the sync already knows', () {
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state, const AccountState(pendingCount: 2));
    expect(cubit.state.hasUnsent, isTrue);
  });

  test('follows the outbox while the screen is open', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);

    statuses.add(const SyncStatus());
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, const AccountState());
    expect(cubit.state.hasUnsent, isFalse);
  });

  test('signOut signs out through the auth service', () async {
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.signOut();

    verify(authService.signOut).called(1);
  });
}
