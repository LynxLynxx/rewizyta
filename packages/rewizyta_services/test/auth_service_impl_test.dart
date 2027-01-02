import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

class MockAuthApi() extends Mock implements AuthApi;

class MockReportingService() extends Mock implements ReportingService;

void main() {
  const user = UserSession(userId: 'user-1');
  const email = 'jan@example.com';
  const password = 'długie hasło';
  late MockAuthApi api;
  late Future<void> Function() clearExports;
  late int cleared;
  late StreamController<UserSession?> sessions;
  late UserSessionObserverImpl observer;
  late MockReportingService reporting;
  late AuthServiceImpl service;

  Matcher failsWith(AuthFailure failure) =>
      throwsA(isA<AuthFailedException>().having((e) => e.failure, 'failure', failure));

  setUpAll(() => registerFallbackValue(StackTrace.empty));

  setUp(() {
    api = MockAuthApi();
    reporting = MockReportingService();
    when(
      () => reporting.recordError(any(), any(), reason: any(named: 'reason')),
    ).thenAnswer((_) async {});
    sessions = StreamController<UserSession?>.broadcast();
    observer = UserSessionObserverImpl();
    when(() => api.currentSession).thenReturn(null);
    when(api.watchSession).thenAnswer((_) => sessions.stream);
    cleared = 0;
    clearExports = () async => cleared++;
    service = AuthServiceImpl(api, observer, reporting, clearExports: () => clearExports());
  });

  tearDown(() async {
    await service.dispose();
    await sessions.close();
    await observer.dispose();
  });

  group('init', () {
    test('seeds the session persisted on the phone', () {
      when(() => api.currentSession).thenReturn(user);

      service.init();

      expect(service.session, user);
    });

    test('stops following after dispose', () async {
      service.init();
      await service.dispose();

      sessions.add(user);
      await pumpEventQueue();

      expect(service.session, isNull);
    });

    test('follows the server: a sign-in, then a sign-out', () async {
      service.init();
      final seen = <UserSession?>[];
      final subscription = service.watchSession().listen(seen.add);

      sessions.add(user);
      await pumpEventQueue();
      sessions.add(null);
      await pumpEventQueue();
      await subscription.cancel();

      expect(seen, [null, user, null]);
    });
  });

  group('signIn', () {
    test('passes the trimmed, lower-cased e-mail', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});

      await service.signIn(email: ' Jan@example.com ', password: password);

      verify(() => api.signIn(email: email, password: password)).called(1);
    });

    test('rejects a malformed e-mail without a call', () async {
      await expectLater(
        service.signIn(email: 'jan@example', password: password),
        failsWith(AuthFailure.invalidEmail),
      );
      verifyNever(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('takes a short password: older accounts still sign in', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});

      await service.signIn(email: email, password: 'abc');

      verify(() => api.signIn(email: email, password: 'abc')).called(1);
    });

    test('rejects an empty password', () async {
      await expectLater(
        service.signIn(email: email, password: ''),
        failsWith(AuthFailure.invalidCredentials),
      );
    });

    test('passes a server failure on', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const AuthFailedException(AuthFailure.invalidCredentials));

      await expectLater(
        service.signIn(email: email, password: password),
        failsWith(AuthFailure.invalidCredentials),
      );
      verifyNever(() => api.resendSignUpCode(any()));
    });

    test('an unconfirmed account gets a new code, then the failure', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const AuthFailedException(AuthFailure.emailNotConfirmed));
      when(() => api.resendSignUpCode(any())).thenAnswer((_) async {});

      await expectLater(
        service.signIn(email: email, password: password),
        failsWith(AuthFailure.emailNotConfirmed),
      );
      verify(() => api.resendSignUpCode(email)).called(1);
    });

    test('a failed resend still reports the unconfirmed account', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const AuthFailedException(AuthFailure.emailNotConfirmed));
      when(
        () => api.resendSignUpCode(any()),
      ).thenThrow(const AuthFailedException(AuthFailure.rateLimited));

      await expectLater(
        service.signIn(email: email, password: password),
        failsWith(AuthFailure.emailNotConfirmed),
      );
    });
  });

  group('signUp', () {
    test('creates the account', () async {
      when(
        () => api.signUp(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});

      await service.signUp(email: 'JAN@example.com', password: password);

      verify(() => api.signUp(email: email, password: password)).called(1);
    });

    test('rejects a password shorter than the minimum without a call', () async {
      await expectLater(
        service.signUp(email: email, password: 'a' * (minPasswordLength - 1)),
        failsWith(AuthFailure.weakPassword),
      );
      verifyNever(
        () => api.signUp(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('rejects a malformed e-mail', () async {
      await expectLater(
        service.signUp(email: 'jan', password: password),
        failsWith(AuthFailure.invalidEmail),
      );
    });
  });

  group('confirmSignUp', () {
    test('sends the digits of the code', () async {
      when(
        () => api.confirmSignUp(
          email: any(named: 'email'),
          code: any(named: 'code'),
        ),
      ).thenAnswer((_) async {});

      await service.confirmSignUp(email: email, code: ' 123 456 ');

      verify(() => api.confirmSignUp(email: email, code: '123456')).called(1);
    });

    test('rejects a malformed e-mail', () async {
      await expectLater(
        service.confirmSignUp(email: 'jan', code: '123456'),
        failsWith(AuthFailure.invalidEmail),
      );
    });

    test('rejects a code of the wrong length without a call', () async {
      await expectLater(
        service.confirmSignUp(email: email, code: '12345'),
        failsWith(AuthFailure.invalidCode),
      );
      verifyNever(
        () => api.confirmSignUp(
          email: any(named: 'email'),
          code: any(named: 'code'),
        ),
      );
    });
  });

  test('resendSignUpCode mails a new code', () async {
    when(() => api.resendSignUpCode(any())).thenAnswer((_) async {});

    await service.resendSignUpCode(' jan@example.com');

    verify(() => api.resendSignUpCode(email)).called(1);
  });

  test('sendPasswordResetCode mails a reset code', () async {
    when(() => api.sendPasswordResetCode(any())).thenAnswer((_) async {});

    await service.sendPasswordResetCode('Jan@example.com');

    verify(() => api.sendPasswordResetCode(email)).called(1);
  });

  test('sendPasswordResetCode rejects a malformed e-mail', () async {
    await expectLater(
      service.sendPasswordResetCode('jan@'),
      failsWith(AuthFailure.invalidEmail),
    );
  });

  test('signOut signs out through the API and clears the session', () async {
    UserSession? current = user;
    when(() => api.currentSession).thenAnswer((_) => current);
    when(api.signOut).thenAnswer((_) async => current = null);
    service.init();

    await service.signOut();

    verify(api.signOut).called(1);
    expect(service.session, isNull);
  });

  test('S436: signOut removes the exported files', () async {
    when(api.signOut).thenAnswer((_) async {});

    await service.signOut();

    expect(cleared, 1);
  });

  test('S436: a clean-up that fails does not stop the sign-out', () async {
    UserSession? current = user;
    when(() => api.currentSession).thenAnswer((_) => current);
    when(api.signOut).thenAnswer((_) async => current = null);
    clearExports = () async => throw StateError('disk');
    service.init();

    await service.signOut();

    expect(service.session, isNull);
  });

  test('a sign-in while the sign-out waited on the server keeps its session', () async {
    const next = UserSession(userId: 'user-2');
    UserSession? current = user;
    when(() => api.currentSession).thenAnswer((_) => current);
    when(api.signOut).thenAnswer((_) async => current = next);
    service.init();

    await service.signOut();

    expect(service.session, next);
  });

  group('a session that ends without signOut', () {
    setUp(() => when(() => api.currentSession).thenReturn(user));

    Future<void> emit(UserSession? session) async {
      sessions.add(session);
      await pumpEventQueue();
    }

    test('S474: removes the exported files, once', () async {
      service.init();

      await emit(null);
      await emit(null);

      expect(cleared, 1);
      expect(service.session, isNull);
    });

    test('S474: a clean-up that fails is only reported', () async {
      final error = StateError('disk');
      clearExports = () async => throw error;
      service.init();

      await emit(null);

      expect(service.session, isNull);
      verify(
        () => reporting.recordError(
          error,
          any(),
          reason: 'clear exports after a session ended',
        ),
      ).called(1);
      verifyNever(api.signOut);
    });

    test('S474: signOut clears when the session ends, not after the server call', () async {
      const next = UserSession(userId: 'user-2');
      UserSession? current = user;
      final server = Completer<void>();
      when(() => api.currentSession).thenAnswer((_) => current);
      when(api.signOut).thenAnswer((_) {
        current = null;
        sessions.add(null);
        return server.future;
      });
      service.init();

      final signedOut = service.signOut();
      await pumpEventQueue();
      expect(cleared, 1);

      current = next;
      await emit(next);
      server.complete();
      await signedOut;

      expect(cleared, 1);
      expect(service.session, next);
    });

    test('S475: a start with a persisted session removes nothing', () async {
      service.init();
      await pumpEventQueue();

      expect(cleared, 0);
    });

    test('S475: a token refresh removes nothing', () async {
      service.init();

      await emit(user);

      expect(cleared, 0);
    });

    test('S475: a sign-in removes nothing', () async {
      when(() => api.currentSession).thenReturn(null);
      service.init();

      await emit(user);

      expect(cleared, 0);
    });
  });

  group('resetPassword', () {
    void stubReset(Future<void> Function() answer) {
      when(
        () => api.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      ).thenAnswer((_) => answer());
    }

    test('keeps the recovery session out until the password is saved', () async {
      service.init();
      final seen = <UserSession?>[];
      final subscription = service.watchSession().listen(seen.add);
      final saved = Completer<void>();
      stubReset(() async {
        // Checking the code signs in before the password is saved.
        sessions.add(user);
        when(() => api.currentSession).thenReturn(user);
        await saved.future;
      });

      final reset = service.resetPassword(email: email, code: '123456', newPassword: password);
      await pumpEventQueue();
      expect(service.session, isNull);

      saved.complete();
      await reset;
      await pumpEventQueue();
      await subscription.cancel();

      expect(service.session, user);
      expect(seen, [null, user]);
      verify(
        () => api.resetPassword(email: email, code: '123456', newPassword: password),
      ).called(1);
    });

    test('a failed reset leaves nobody signed in', () async {
      service.init();
      stubReset(() {
        sessions.add(user);
        return Future.error(const AuthFailedException(AuthFailure.resetIncomplete));
      });

      await expectLater(
        service.resetPassword(email: email, code: '123456', newPassword: password),
        failsWith(AuthFailure.resetIncomplete),
      );
      await pumpEventQueue();

      expect(service.session, isNull);
    });

    test('rejects a short new password, a bad code and a bad e-mail without a call', () async {
      await expectLater(
        service.resetPassword(email: 'jan@', code: '123456', newPassword: password),
        failsWith(AuthFailure.invalidEmail),
      );
      await expectLater(
        service.resetPassword(email: email, code: '123456', newPassword: 'short'),
        failsWith(AuthFailure.weakPassword),
      );
      await expectLater(
        service.resetPassword(email: email, code: '12', newPassword: password),
        failsWith(AuthFailure.invalidCode),
      );
      verifyNever(
        () => api.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      );
    });
  });

  group('email', () {
    test("S308 is the signed-in account's address", () {
      when(() => api.email).thenReturn(email);

      expect(service.email, email);
    });

    test('S308 is null without a session', () {
      when(() => api.email).thenReturn(null);

      expect(service.email, isNull);
    });
  });

  group('changePassword', () {
    const newPassword = 'jeszcze dłuższe hasło';

    setUp(() {
      when(() => api.currentSession).thenReturn(user);
      when(() => api.email).thenReturn(email);
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});
      when(() => api.updatePassword(any())).thenAnswer((_) async {});
    });

    Future<void> change({String current = password, String next = newPassword}) =>
        service.changePassword(currentPassword: current, newPassword: next);

    void verifyNoCalls() {
      verifyNever(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
      verifyNever(() => api.updatePassword(any()));
    }

    test('S309 signs in with the current password, then saves the new one', () async {
      service.init();
      final seen = <UserSession?>[];
      final subscription = service.watchSession().listen(seen.add);
      // The sign-in reports the same user's session again.
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => sessions.add(user));

      await change();
      await pumpEventQueue();
      await subscription.cancel();

      verifyInOrder([
        () => api.signIn(email: email, password: password),
        () => api.updatePassword(newPassword),
      ]);
      expect(seen, [user]);
    });

    test('S309 a short new password makes no call', () async {
      await expectLater(
        change(next: 'a' * (minPasswordLength - 1)),
        failsWith(AuthFailure.weakPassword),
      );
      verifyNoCalls();
    });

    test('an empty current password makes no call', () async {
      await expectLater(change(current: ''), failsWith(AuthFailure.invalidCredentials));
      verifyNoCalls();
    });

    test('without a session it makes no call', () async {
      when(() => api.currentSession).thenReturn(null);
      when(() => api.email).thenReturn(null);

      await expectLater(change(), failsWith(AuthFailure.unknown));
      verifyNoCalls();
    });

    test('S309 a refused sign-in never reaches updatePassword', () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(const AuthFailedException(AuthFailure.invalidCredentials));

      await expectLater(change(), failsWith(AuthFailure.invalidCredentials));
      verifyNever(() => api.updatePassword(any()));
      verifyNever(api.signOut);
    });

    test('a sign-out during the sign-in is not undone by it', () async {
      var current = user as UserSession?;
      when(() => api.currentSession).thenAnswer((_) => current);
      when(api.signOut).thenAnswer((_) async {
        current = null;
        sessions.add(null);
      });
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        await service.signOut();
        // The server's answer saves the session again.
        current = user;
        sessions.add(user);
        await pumpEventQueue();
      });
      service.init();
      final seen = <UserSession?>[];
      final subscription = service.watchSession().listen(seen.add);

      await expectLater(change(), failsWith(AuthFailure.unknown));
      await pumpEventQueue();
      await subscription.cancel();

      expect(seen, [user, null]);
      expect(current, isNull);
      verifyNever(() => api.updatePassword(any()));
    });

    test("S309 another user's session after the sign-in stops it", () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        when(() => api.currentSession).thenReturn(const UserSession(userId: 'user-2'));
      });

      await expectLater(change(), failsWith(AuthFailure.unknown));
      verifyNever(() => api.updatePassword(any()));
    });

    const otherEmail = 'ola@example.com';
    for (final (address, next) in [
      (email, user),
      (otherEmail, const UserSession(userId: 'user-2')),
    ]) {
      for (final succeeds in [true, false]) {
        test('a sign-in after a sign-out waits for the pending one '
            '($address, it ${succeeds ? 'succeeds' : 'fails'})', () async {
          var current = user as UserSession?;
          void become(UserSession? session) {
            current = session;
            sessions.add(session);
          }

          final answer = Completer<void>();
          var calls = 0;
          when(() => api.currentSession).thenAnswer((_) => current);
          when(api.signOut).thenAnswer((_) async => become(null));
          when(
            () => api.signIn(
              email: any(named: 'email'),
              password: any(named: 'password'),
            ),
          ).thenAnswer((_) async {
            if (calls++ > 0) return become(next);
            await answer.future;
            if (!succeeds) throw const AuthFailedException(AuthFailure.offline);
            become(user);
          });
          service.init();

          final changed = expectLater(change(), throwsA(isA<AuthFailedException>()));
          await service.signOut();
          final signedIn = service.signIn(email: address, password: password);
          await pumpEventQueue();
          answer.complete();
          await changed;
          await signedIn;
          await pumpEventQueue();

          expect(current, next);
          expect(service.session, next);
          verifyNever(() => api.updatePassword(any()));
        });
      }
    }
  });

  group('reauthenticate', () {
    setUp(() {
      when(() => api.currentSession).thenReturn(user);
      when(() => api.email).thenReturn(email);
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});
    });

    test('signs the current account in again and changes no password', () async {
      await service.reauthenticate(password);

      verify(() => api.signIn(email: email, password: password)).called(1);
      verifyNever(() => api.updatePassword(any()));
      verifyNever(() => api.resendSignUpCode(any()));
    });

    test('without a session it makes no call', () async {
      when(() => api.currentSession).thenReturn(null);

      await expectLater(service.reauthenticate(password), failsWith(AuthFailure.unknown));

      verifyNever(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test("another account's session afterwards is a failure", () async {
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        when(() => api.currentSession).thenReturn(const UserSession(userId: 'user-2'));
      });

      await expectLater(service.reauthenticate(password), failsWith(AuthFailure.unknown));
    });
  });

  group('holdSession', () {
    setUp(() {
      when(() => api.currentSession).thenReturn(user);
      when(() => api.email).thenReturn(email);
      when(api.signOut).thenAnswer((_) async {});
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {});
    });

    test('starts the action at once and returns its value', () async {
      var started = false;

      final result = service.holdSession(() async {
        started = true;
        return 7;
      });

      expect(started, isTrue);
      expect(await result, 7);
    });

    for (final fails in [false, true]) {
      test('signOut and signIn wait while held, also when the action '
          '${fails ? 'throws' : 'succeeds'}', () async {
        final release = Completer<void>();
        final held = service.holdSession(() async {
          await release.future;
          if (fails) throw StateError('boom');
        });
        final outcome = expectLater(held, fails ? throwsStateError : completes);
        final signedOut = service.signOut();
        final signedIn = service.signIn(email: email, password: password);
        final reauthenticated = service.reauthenticate(password);
        await pumpEventQueue();
        verifyNever(api.signOut);
        verifyNever(
          () => api.signIn(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        );

        release.complete();
        await outcome;
        await Future.wait([signedOut, signedIn, reauthenticated]);

        verify(api.signOut).called(1);
        verify(() => api.signIn(email: email, password: password)).called(2);
      });
    }

    test('a sign-out queued behind a queued re-authentication still ends the session', () async {
      var current = user as UserSession?;
      final answer = Completer<void>();
      when(() => api.currentSession).thenAnswer((_) => current);
      when(api.signOut).thenAnswer((_) async => current = null);
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        await answer.future;
        current = user;
      });
      final release = Completer<void>();
      final held = service.holdSession(() => release.future);
      final reauthenticated = expectLater(
        service.reauthenticate(password),
        failsWith(AuthFailure.unknown),
      );
      final signedOut = service.signOut();

      release.complete();
      await held;
      await signedOut;
      answer.complete();
      await reauthenticated;

      expect(current, isNull);
      expect(service.session, isNull);
    });

    test('a sign-in does not run beside a re-authentication queued behind the hold', () async {
      final answer = Completer<void>();
      var calls = 0;
      when(
        () => api.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        if (++calls == 1) await answer.future;
      });
      final release = Completer<void>();
      final held = service.holdSession(() => release.future);
      final reauthenticated = service.reauthenticate(password);
      final signedIn = service.signIn(email: email, password: password);

      release.complete();
      await held;
      await pumpEventQueue();
      expect(calls, 1);

      answer.complete();
      await Future.wait([reauthenticated, signedIn]);
      expect(calls, 2);
    });

    test('confirmSignUp and resetPassword wait too', () async {
      when(
        () => api.confirmSignUp(
          email: any(named: 'email'),
          code: any(named: 'code'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => api.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      ).thenAnswer((_) async {});
      final release = Completer<void>();
      final held = service.holdSession(() => release.future);
      final confirmed = service.confirmSignUp(email: email, code: '123456');
      final reset = service.resetPassword(email: email, code: '123456', newPassword: password);
      await pumpEventQueue();
      verifyNever(
        () => api.confirmSignUp(
          email: any(named: 'email'),
          code: any(named: 'code'),
        ),
      );
      verifyNever(
        () => api.resetPassword(
          email: any(named: 'email'),
          code: any(named: 'code'),
          newPassword: any(named: 'newPassword'),
        ),
      );

      release.complete();
      await Future.wait([held, confirmed, reset]);

      verify(() => api.confirmSignUp(email: email, code: '123456')).called(1);
      verify(
        () => api.resetPassword(email: email, code: '123456', newPassword: password),
      ).called(1);
    });

    test('a second hold runs after the first and keeps others waiting', () async {
      final first = Completer<void>();
      final second = Completer<void>();
      var secondStarted = false;
      final one = service.holdSession(() => first.future);
      final two = service.holdSession(() {
        secondStarted = true;
        return second.future;
      });
      final signedOut = service.signOut();
      await pumpEventQueue();
      expect(secondStarted, isFalse);

      first.complete();
      await pumpEventQueue();
      expect(secondStarted, isTrue);
      verifyNever(api.signOut);

      second.complete();
      await Future.wait([one, two, signedOut]);
      verify(api.signOut).called(1);
    });
  });
}
