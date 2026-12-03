import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockAuthService() extends Mock implements AuthService;

void main() {
  const user = UserSession(userId: 'user-1');
  late MockAuthService authService;
  late StreamController<UserSession?> sessions;

  setUp(() {
    authService = MockAuthService();
    sessions = StreamController<UserSession?>.broadcast();
    when(authService.watchSession).thenAnswer((_) => sessions.stream);
  });

  tearDown(() => sessions.close());

  test('starts signed in from the persisted session, with no network', () {
    when(() => authService.session).thenReturn(user);

    expect(SessionCubit(authService).state, const SessionState(isSignedIn: true));
  });

  test('starts signed out without a session', () {
    when(() => authService.session).thenReturn(null);

    expect(SessionCubit(authService).state, const SessionState(isSignedIn: false));
  });

  blocTest<SessionCubit, SessionState>(
    'follows the session: a sign-in, then a sign-out from the server',
    setUp: () => when(() => authService.session).thenReturn(null),
    build: () => SessionCubit(authService),
    act: (cubit) async {
      cubit.init();
      sessions.add(user);
      await pumpEventQueue();
      sessions.add(null);
    },
    expect: () => const [SessionState(isSignedIn: true), SessionState(isSignedIn: false)],
  );
}
