import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockGoTrueClient() extends Mock implements GoTrueClient;

User _userWith({List<UserIdentity>? identities}) => User(
  id: 'user-1',
  appMetadata: const {},
  userMetadata: const {},
  aud: '',
  createdAt: '',
  identities: identities,
);

final _user = _userWith();
final _session = Session(accessToken: 'token', tokenType: 'bearer', user: _user);

void main() {
  const email = 'jan@example.com';
  const password = 'długie hasło';
  late MockGoTrueClient auth;
  late SupabaseAuthApi api;

  Matcher failsWith(AuthFailure failure) =>
      throwsA(isA<AuthFailedException>().having((e) => e.failure, 'failure', failure));

  setUpAll(() => registerFallbackValue(UserAttributes()));

  setUp(() {
    auth = MockGoTrueClient();
    api = SupabaseAuthApi(auth);
  });

  group('session', () {
    test('currentSession is the persisted one, by user id', () {
      when(() => auth.currentSession).thenReturn(_session);

      expect(api.currentSession, const UserSession(userId: 'user-1'));
    });

    test('a refresh that fails offline keeps the session; only signedOut ends it', () async {
      final states = StreamController<AuthState>.broadcast();
      addTearDown(states.close);
      when(() => auth.onAuthStateChange).thenAnswer((_) => states.stream);
      final seen = <UserSession?>[];
      final errors = <Object>[];
      final subscription = api.watchSession().listen(seen.add, onError: errors.add);
      addTearDown(subscription.cancel);

      states
        ..add(AuthState(AuthChangeEvent.initialSession, _session))
        ..addError(AuthRetryableFetchException(message: 'SocketException'))
        ..addError(AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502'))
        ..add(AuthState(AuthChangeEvent.tokenRefreshed, _session))
        ..add(const AuthState(AuthChangeEvent.signedOut, null));
      await pumpEventQueue();

      const user = UserSession(userId: 'user-1');
      expect(seen, [user, user, null]);
      expect(errors, isEmpty);
    });
  });

  group('calls', () {
    test('signIn signs in with the password', () async {
      when(
        () => auth.signInWithPassword(email: email, password: password),
      ).thenAnswer((_) async => AuthResponse(session: _session));

      await api.signIn(email: email, password: password);

      verify(() => auth.signInWithPassword(email: email, password: password)).called(1);
    });

    testWidgets('a call with no answer gives up as offline', (tester) async {
      final never = Completer<AuthResponse>();
      when(
        () => auth.signInWithPassword(email: email, password: password),
      ).thenAnswer((_) => never.future);

      final signIn = expectLater(
        api.signIn(email: email, password: password),
        failsWith(AuthFailure.offline),
      );
      await tester.pump(SupabaseAuthApi.timeout + const Duration(seconds: 1));
      await signIn;
    });

    test('signOut signs out on this phone', () async {
      when(() => auth.signOut()).thenAnswer((_) async {});

      await api.signOut();

      verify(() => auth.signOut()).called(1);
    });

    test('signOut offline still succeeds: the local session is already gone', () async {
      when(() => auth.signOut()).thenThrow(AuthRetryableFetchException(message: 'offline'));

      await expectLater(api.signOut(), completes);
    });

    testWidgets('a signOut with no answer gives up quietly', (tester) async {
      when(() => auth.signOut()).thenAnswer((_) => Completer<void>().future);

      final signOut = expectLater(api.signOut(), completes);
      await tester.pump(SupabaseAuthApi.timeout + const Duration(seconds: 1));
      await signOut;
    });

    test('signIn maps wrong credentials', () async {
      when(() => auth.signInWithPassword(email: email, password: password)).thenThrow(
        const AuthApiException('Invalid login credentials', code: 'invalid_credentials'),
      );

      await expectLater(
        api.signIn(email: email, password: password),
        failsWith(AuthFailure.invalidCredentials),
      );
    });

    test('signUp without a session waits for the code', () async {
      when(() => auth.signUp(email: email, password: password)).thenAnswer(
        (_) async => AuthResponse(user: _userWith(identities: [_identity])),
      );

      await api.signUp(email: email, password: password);

      verify(() => auth.signUp(email: email, password: password)).called(1);
    });

    test('signUp to a confirmed address answers a user without identities: e-mail taken', () async {
      when(
        () => auth.signUp(email: email, password: password),
      ).thenAnswer((_) async => AuthResponse(user: _userWith(identities: const [])));

      await expectLater(
        api.signUp(email: email, password: password),
        failsWith(AuthFailure.emailTaken),
      );
    });

    test('confirmSignUp verifies the code as an e-mail code', () async {
      when(
        () => auth.verifyOTP(email: email, token: '123456', type: OtpType.email),
      ).thenAnswer((_) async => AuthResponse(session: _session));

      await api.confirmSignUp(email: email, code: '123456');

      verify(() => auth.verifyOTP(email: email, token: '123456', type: OtpType.email)).called(1);
    });

    test('resendSignUpCode resends the sign-up mail', () async {
      when(
        () => auth.resend(email: email, type: OtpType.signup),
      ).thenAnswer((_) async => ResendResponse());

      await api.resendSignUpCode(email);

      verify(() => auth.resend(email: email, type: OtpType.signup)).called(1);
    });

    test('sendPasswordResetCode asks for the recovery mail', () async {
      when(() => auth.resetPasswordForEmail(email)).thenAnswer((_) async {});

      await api.sendPasswordResetCode(email);

      verify(() => auth.resetPasswordForEmail(email)).called(1);
    });
  });

  group('resetPassword', () {
    setUp(() {
      when(
        () => auth.verifyOTP(email: email, token: '123456', type: OtpType.recovery),
      ).thenAnswer((_) async => AuthResponse(session: _session));
    });

    Future<void> reset() => api.resetPassword(email: email, code: '123456', newPassword: password);

    test('checks the code, then saves the password', () async {
      when(() => auth.updateUser(any())).thenAnswer((_) async => UserResponse.fromJson({}));

      await reset();

      final attributes =
          verify(() => auth.updateUser(captureAny())).captured.single as UserAttributes;
      expect(attributes.password, password);
    });

    test('a wrong code saves nothing', () async {
      when(
        () => auth.verifyOTP(email: email, token: '123456', type: OtpType.recovery),
      ).thenThrow(const AuthApiException('Token has expired or is invalid', code: 'otp_expired'));

      await expectLater(reset(), failsWith(AuthFailure.invalidCode));
      verifyNever(() => auth.updateUser(any()));
    });

    test('the same password as before counts as saved', () async {
      when(() => auth.updateUser(any())).thenThrow(
        const AuthApiException('New password should be different', code: 'same_password'),
      );

      await reset();

      verifyNever(() => auth.signOut());
    });

    test('a password the server rejects also spends the code', () async {
      when(() => auth.updateUser(any())).thenThrow(
        AuthWeakPasswordException(message: 'weak', statusCode: '422', reasons: const []),
      );
      when(() => auth.signOut()).thenAnswer((_) async {});

      await expectLater(reset(), failsWith(AuthFailure.resetIncomplete));
      verify(() => auth.signOut()).called(1);
    });

    testWidgets('a sign-out with no answer still ends the reset', (tester) async {
      when(() => auth.updateUser(any())).thenThrow(AuthRetryableFetchException(message: 'offline'));
      when(() => auth.signOut()).thenAnswer((_) => Completer<void>().future);

      final result = expectLater(reset(), failsWith(AuthFailure.resetIncomplete));
      await tester.pump(SupabaseAuthApi.timeout + const Duration(seconds: 1));
      await result;
    });

    test('a password that is not saved signs out and asks for a new code', () async {
      when(() => auth.updateUser(any())).thenThrow(AuthRetryableFetchException(message: 'offline'));
      when(() => auth.signOut()).thenThrow(AuthRetryableFetchException(message: 'offline'));

      await expectLater(reset(), failsWith(AuthFailure.resetIncomplete));
      verify(() => auth.signOut()).called(1);
    });
  });

  group('updatePassword', () {
    Future<void> update() => api.updatePassword(password);

    void stubUpdate(Object error) => when(() => auth.updateUser(any())).thenThrow(error);

    test("email is the persisted session's", () {
      when(() => auth.currentSession).thenReturn(
        Session(
          accessToken: 'token',
          tokenType: 'bearer',
          user: User.fromJson({'id': 'user-1', 'email': email})!,
        ),
      );

      expect(api.email, email);
    });

    test('S310 saves the password', () async {
      when(
        () => auth.updateUser(any()),
      ).thenAnswer((_) async => UserResponse.fromJson({'id': 'user-1'}));

      await update();

      final attributes =
          verify(() => auth.updateUser(captureAny())).captured.single as UserAttributes;
      expect(attributes.password, password);
    });

    test('S310 the same password as before counts as saved', () async {
      stubUpdate(const AuthApiException('', code: 'same_password'));

      await expectLater(update(), completes);
    });

    testWidgets('S310 no answer in time: unconfirmed', (tester) async {
      when(() => auth.updateUser(any())).thenAnswer((_) => Completer<UserResponse>().future);

      final result = expectLater(update(), failsWith(AuthFailure.passwordUnconfirmed));
      await tester.pump(SupabaseAuthApi.timeout + const Duration(seconds: 1));
      await result;
    });

    test('S310 a 503 or no response: unconfirmed, and the session stays', () async {
      for (final statusCode in ['503', null]) {
        stubUpdate(AuthRetryableFetchException(message: 'x', statusCode: statusCode));

        await expectLater(update(), failsWith(AuthFailure.passwordUnconfirmed));
      }
      verifyNever(() => auth.signOut());
    });

    test('an answer without a user: unconfirmed', () async {
      when(() => auth.updateUser(any())).thenAnswer((_) async => UserResponse.fromJson({}));

      await expectLater(update(), failsWith(AuthFailure.passwordUnconfirmed));
    });

    test('an answer that does not parse: unconfirmed', () async {
      stubUpdate(const FormatException());

      await expectLater(update(), failsWith(AuthFailure.passwordUnconfirmed));
    });

    test('S310 a password the server rejects is weak', () async {
      stubUpdate(AuthWeakPasswordException(message: '', statusCode: '422', reasons: const []));

      await expectLater(update(), failsWith(AuthFailure.weakPassword));
    });
  });

  group('authFailure', () {
    AuthFailure failureOf(AuthException error) => authFailure(error).failure;
    AuthFailure coded(String code) => failureOf(AuthApiException('', code: code));

    test('no response is offline; a server error is unknown', () {
      expect(failureOf(AuthRetryableFetchException(message: 'x')), AuthFailure.offline);
      expect(
        failureOf(AuthRetryableFetchException(message: 'x', statusCode: '503')),
        AuthFailure.unknown,
      );
    });

    test('maps the GoTrue codes', () {
      expect(coded('invalid_credentials'), AuthFailure.invalidCredentials);
      expect(coded('email_not_confirmed'), AuthFailure.emailNotConfirmed);
      expect(coded('user_already_exists'), AuthFailure.emailTaken);
      expect(coded('email_exists'), AuthFailure.emailTaken);
      expect(coded('email_address_invalid'), AuthFailure.invalidEmail);
      expect(coded('validation_failed'), AuthFailure.invalidEmail);
      expect(coded('otp_expired'), AuthFailure.invalidCode);
      expect(coded('over_request_rate_limit'), AuthFailure.rateLimited);
      expect(coded('over_email_send_rate_limit'), AuthFailure.rateLimited);
      expect(coded('signup_disabled'), AuthFailure.unknown);
      expect(failureOf(const AuthException('no code')), AuthFailure.unknown);
    });

    test('a weak password, with or without the code', () {
      expect(
        failureOf(AuthWeakPasswordException(message: '', statusCode: '422', reasons: const [])),
        AuthFailure.weakPassword,
      );
      expect(coded('weak_password'), AuthFailure.weakPassword);
    });
  });
}

const _identity = UserIdentity(
  id: 'identity-1',
  userId: 'user-1',
  identityData: {},
  identityId: 'identity-1',
  provider: 'email',
  createdAt: '',
  lastSignInAt: '',
);
