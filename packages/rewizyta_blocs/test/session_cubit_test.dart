import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockAuthService() extends Mock implements AuthService;

class MockSyncService() extends Mock implements SyncService;

void main() {
  const user = UserSession(userId: 'user-1');
  late MockAuthService authService;
  late MockSyncService syncService;
  late StreamController<UserSession?> sessions;
  late StreamController<SyncStatus> statuses;
  UserSession? session;
  var isRestored = true;
  var status = const SyncStatus();

  setUp(() {
    authService = MockAuthService();
    syncService = MockSyncService();
    sessions = StreamController<UserSession?>.broadcast();
    statuses = StreamController<SyncStatus>.broadcast();
    session = null;
    isRestored = true;
    status = const SyncStatus();
    when(authService.watchSession).thenAnswer((_) => sessions.stream);
    when(() => authService.session).thenAnswer((_) => session);
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
    when(() => syncService.isRestored).thenAnswer((_) => isRestored);
    when(() => syncService.status).thenAnswer((_) => status);
  });

  tearDown(() async {
    await sessions.close();
    await statuses.close();
  });

  SessionCubit build() => SessionCubit(authService, syncService);

  test('starts in the app from a persisted session whose data the phone holds', () {
    session = user;

    expect(build().state, const SessionState(gate: SessionGate.ready));
  });

  test('starts on the restore screen when the phone does not hold the data', () {
    session = user;
    isRestored = false;

    expect(build().state, const SessionState(gate: SessionGate.restoring));
  });

  test('starts on the first-run screen when the account never had a catalogue', () {
    session = user;
    status = const SyncStatus(restoredUserId: 'user-1', needsOnboarding: true);

    expect(build().state, const SessionState(gate: SessionGate.onboarding));
  });

  blocTest<SessionCubit, SessionState>(
    'S20: one status change takes the gate from restoring to onboarding, never through ready',
    setUp: () {
      session = user;
      isRestored = false;
    },
    build: build,
    act: (cubit) async {
      cubit.init();
      await pumpEventQueue();
      isRestored = true;
      status = const SyncStatus(restoredUserId: 'user-1', needsOnboarding: true);
      statuses.add(status);
    },
    expect: () => const [SessionState(gate: SessionGate.onboarding)],
  );

  test('starts signed out without a session', () {
    expect(build().state, const SessionState(gate: SessionGate.signedOut));
  });

  blocTest<SessionCubit, SessionState>(
    'follows the session: a sign-in, then a sign-out from the server',
    build: build,
    act: (cubit) async {
      cubit.init();
      session = user;
      sessions.add(user);
      await pumpEventQueue();
      session = null;
      sessions.add(null);
    },
    expect: () => const [
      SessionState(gate: SessionGate.ready),
      SessionState(gate: SessionGate.signedOut),
    ],
  );

  blocTest<SessionCubit, SessionState>(
    'S21: a restored account with a catalogue goes from restoring to ready',
    setUp: () {
      session = user;
      isRestored = false;
    },
    build: build,
    act: (cubit) async {
      cubit.init();
      await pumpEventQueue();
      isRestored = true;
      statuses.add(const SyncStatus(restoredUserId: 'user-1'));
    },
    expect: () => const [SessionState(gate: SessionGate.ready)],
  );

  blocTest<SessionCubit, SessionState>(
    'reads both services on every event, so a sign-in never shows stale data',
    build: build,
    act: (cubit) {
      cubit.init();
      // Another account signs in: the payload says signed in, the sync says
      // its data is not here.
      session = const UserSession(userId: 'user-2');
      isRestored = false;
      sessions.add(session);
    },
    expect: () => const [SessionState(gate: SessionGate.restoring)],
  );
}
