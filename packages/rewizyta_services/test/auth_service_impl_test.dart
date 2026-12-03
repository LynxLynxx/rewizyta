import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

class MockAuthApi() extends Mock implements AuthApi;

void main() {
  const user = UserSession(userId: 'user-1');
  const email = 'jan@example.com';
  const password = 'długie hasło';
  late MockAuthApi api;
  late StreamController<UserSession?> sessions;
  late UserSessionObserverImpl observer;
  late AuthServiceImpl service;

  Matcher failsWith(AuthFailure failure) =>
      throwsA(isA<AuthFailedException>().having((e) => e.failure, 'failure', failure));

  setUp(() {
    api = MockAuthApi();
    sessions = StreamController<UserSession?>.broadcast();
    observer = UserSessionObserverImpl();
    when(() => api.currentSession).thenReturn(null);
    when(api.watchSession).thenAnswer((_) => sessions.stream);
    service = AuthServiceImpl(api, observer);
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

  test('a sign-in while the sign-out waited on the server keeps its session', () async {
    const next = UserSession(userId: 'user-2');
    UserSession? current = user;
    when(() => api.currentSession).thenAnswer((_) => current);
    when(api.signOut).thenAnswer((_) async => current = next);
    service.init();

    await service.signOut();

    expect(service.session, next);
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
}
