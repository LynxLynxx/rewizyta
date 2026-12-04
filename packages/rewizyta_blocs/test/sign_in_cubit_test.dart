import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockAuthService() extends Mock implements AuthService;

void main() {
  const email = 'jan@example.com';
  const password = 'długie hasło';
  late MockAuthService authService;

  SignInCubit build() => SignInCubit(authService);

  setUp(() => authService = MockAuthService());

  group('SignInState', () {
    test('sign in needs an e-mail and any password', () {
      expect(const SignInState(email: email).canSubmit, isFalse);
      expect(const SignInState(email: email, password: 'abc').canSubmit, isTrue);
      expect(const SignInState(email: 'jan', password: 'abc').canSubmit, isFalse);
      expect(
        const SignInState(email: email, password: 'abc', isBusy: true).canSubmit,
        isFalse,
      );
    });

    test('a new password needs the minimum length', () {
      const short = SignInState(step: SignInStep.signUp, email: email, password: 'abc');
      expect(short.canSubmit, isFalse);
      expect(short.copyWith(password: password).canSubmit, isTrue);
    });

    test('a code needs six digits, spaces allowed', () {
      const confirm = SignInState(step: SignInStep.confirmSignUp, email: email);
      expect(confirm.copyWith(code: '12345').canSubmit, isFalse);
      expect(confirm.copyWith(code: '123 456').canSubmit, isTrue);
      const reset = SignInState(step: SignInStep.resetPassword, email: email, code: '123456');
      expect(reset.canSubmit, isFalse);
      expect(reset.copyWith(password: password).canSubmit, isTrue);
    });

    test('an empty e-mail or code is not an error yet', () {
      const state = SignInState(step: SignInStep.confirmSignUp, email: '  ', code: ' ');

      expect(state.emailError, isNull);
      expect(state.codeError, isNull);
    });

    test('toString leaves out the password, the code and the e-mail', () {
      final text = const SignInState(email: email, password: password, code: '123456').toString();

      expect(text, isNot(contains(password)));
      expect(text, isNot(contains('123456')));
      expect(text, isNot(contains(email)));
    });
  });

  group('steps', () {
    blocTest<SignInCubit, SignInState>(
      'goTo keeps the e-mail and clears the code; a reset starts with no password',
      build: build,
      seed: () => const SignInState(email: email, password: password, code: '1'),
      act: (cubit) => cubit
        ..goTo(SignInStep.signUp)
        ..goTo(SignInStep.requestReset),
      expect: () => const [
        SignInState(step: SignInStep.signUp, email: email, password: password),
        SignInState(step: SignInStep.requestReset, email: email),
      ],
    );

    blocTest<SignInCubit, SignInState>(
      'update keeps what was typed',
      build: build,
      act: (cubit) => cubit
        ..update(email: email)
        ..update(password: password),
      expect: () => const [
        SignInState(email: email),
        SignInState(email: email, password: password),
      ],
    );

    blocTest<SignInCubit, SignInState>(
      'update names an e-mail or a code in the wrong shape until it is right',
      build: build,
      seed: () => const SignInState(step: SignInStep.confirmSignUp),
      act: (cubit) => cubit
        ..update(email: 'jan@')
        ..update(email: email)
        ..update(code: '12345')
        ..update(code: '123 456'),
      expect: () => [
        isA<SignInState>().having((s) => s.emailError, 'emailError', SignInFieldError.emailInvalid),
        isA<SignInState>().having((s) => s.emailError, 'emailError', isNull),
        isA<SignInState>().having((s) => s.codeError, 'codeError', SignInFieldError.codeInvalid),
        isA<SignInState>().having((s) => s.codeError, 'codeError', isNull),
      ],
    );
  });

  group('submit', () {
    blocTest<SignInCubit, SignInState>(
      'signs in; the gate leaves the page',
      setUp: () => when(
        () => authService.signIn(email: email, password: password),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => const SignInState(email: email, password: password),
      act: (cubit) => cubit.submit(),
      expect: () => const [
        SignInState(email: email, password: password, isBusy: true),
        SignInState(email: email, password: password),
      ],
      verify: (_) => verify(() => authService.signIn(email: email, password: password)).called(1),
    );

    blocTest<SignInCubit, SignInState>(
      'does nothing while the form is incomplete',
      build: build,
      seed: () => const SignInState(email: email),
      act: (cubit) => cubit.submit(),
      expect: () => const <SignInState>[],
    );

    test('wrong credentials leave the form and show the error', () async {
      when(
        () => authService.signIn(email: email, password: password),
      ).thenThrow(const AuthFailedException(AuthFailure.invalidCredentials));
      final cubit = build()..update(email: email, password: password);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      await cubit.submit();
      await pumpEventQueue();

      expect(cubit.state, const SignInState(email: email, password: password));
      expect(errors, [const LocalizedAuthFailedException(AuthFailure.invalidCredentials)]);
      await sub.cancel();
      await cubit.close();
    });

    blocTest<SignInCubit, SignInState>(
      'an unconfirmed account goes to the code step',
      setUp: () => when(
        () => authService.signIn(email: email, password: password),
      ).thenThrow(const AuthFailedException(AuthFailure.emailNotConfirmed)),
      build: build,
      seed: () => const SignInState(email: email, password: password),
      act: (cubit) => cubit.submit(),
      expect: () => const [
        SignInState(email: email, password: password, isBusy: true),
        SignInState(step: SignInStep.confirmSignUp, email: email, password: password),
      ],
    );

    test('a call that ends after the page closed emits nothing', () async {
      final pending = Completer<void>();
      when(
        () => authService.signIn(email: email, password: password),
      ).thenAnswer((_) => pending.future);
      final cubit = build()..update(email: email, password: password);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      final submit = cubit.submit();
      await cubit.close();
      pending.completeError(const AuthFailedException(AuthFailure.invalidCredentials));
      await submit;

      expect(errors, isEmpty);
      await sub.cancel();
    });

    blocTest<SignInCubit, SignInState>(
      'creating the account moves to the code step',
      setUp: () => when(
        () => authService.signUp(email: email, password: password),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => const SignInState(step: SignInStep.signUp, email: email, password: password),
      act: (cubit) => cubit.submit(),
      expect: () => const [
        SignInState(step: SignInStep.signUp, email: email, password: password, isBusy: true),
        SignInState(step: SignInStep.confirmSignUp, email: email, password: password),
      ],
    );

    test('a taken e-mail stays on account creation with the error', () async {
      when(
        () => authService.signUp(email: email, password: password),
      ).thenThrow(const AuthFailedException(AuthFailure.emailTaken));
      final cubit = build()
        ..update(email: email, password: password)
        ..goTo(SignInStep.signUp);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      await cubit.submit();
      await pumpEventQueue();

      expect(
        cubit.state,
        const SignInState(step: SignInStep.signUp, email: email, password: password),
      );
      expect(errors, [const LocalizedAuthFailedException(AuthFailure.emailTaken)]);
      await sub.cancel();
      await cubit.close();
    });

    test('an unexpected error frees the form and is reported', () async {
      when(
        () => authService.signIn(email: email, password: password),
      ).thenThrow(Exception('bug'));
      // Before the cubit: it keeps the observer it was built with.
      final reported = <Object>[];
      final previous = Bloc.observer;
      Bloc.observer = _ErrorObserver(reported);
      addTearDown(() => Bloc.observer = previous);
      final cubit = build()..update(email: email, password: password);
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      await cubit.submit();
      await pumpEventQueue();

      expect(cubit.state.isBusy, isFalse);
      expect(errors.single, isA<LocalizedUnknownException>());
      expect(reported, hasLength(1));
      await sub.cancel();
      await cubit.close();
    });

    blocTest<SignInCubit, SignInState>(
      'a busy form ignores submit, resend and step changes',
      build: build,
      seed: () => const SignInState(email: email, password: password, isBusy: true),
      act: (cubit) async {
        await cubit.submit();
        await cubit.resendCode();
        cubit.goTo(SignInStep.signUp);
      },
      expect: () => const <SignInState>[],
      verify: (_) {
        verifyNever(
          () => authService.signIn(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        );
        verifyNever(() => authService.resendSignUpCode(any()));
      },
    );

    blocTest<SignInCubit, SignInState>(
      'confirms the sign-up code',
      setUp: () => when(
        () => authService.confirmSignUp(email: email, code: '123456'),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => const SignInState(step: SignInStep.confirmSignUp, email: email, code: '123456'),
      act: (cubit) => cubit.submit(),
      verify: (_) =>
          verify(() => authService.confirmSignUp(email: email, code: '123456')).called(1),
    );

    blocTest<SignInCubit, SignInState>(
      'asking for a reset code moves to the reset step',
      setUp: () => when(() => authService.sendPasswordResetCode(email)).thenAnswer((_) async {}),
      build: build,
      seed: () => const SignInState(step: SignInStep.requestReset, email: email),
      act: (cubit) => cubit.submit(),
      expect: () => const [
        SignInState(step: SignInStep.requestReset, email: email, isBusy: true),
        SignInState(step: SignInStep.resetPassword, email: email),
      ],
    );

    blocTest<SignInCubit, SignInState>(
      'resets the password with the code',
      setUp: () => when(
        () => authService.resetPassword(email: email, code: '123456', newPassword: password),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => const SignInState(
        step: SignInStep.resetPassword,
        email: email,
        code: '123456',
        password: password,
      ),
      act: (cubit) => cubit.submit(),
      verify: (_) => verify(
        () => authService.resetPassword(email: email, code: '123456', newPassword: password),
      ).called(1),
    );

    test('a reset that spent the code goes back to asking for a new one', () async {
      when(
        () => authService.resetPassword(email: email, code: '123456', newPassword: password),
      ).thenThrow(const AuthFailedException(AuthFailure.resetIncomplete));
      final cubit = SignInCubit(authService)
        ..emit(
          const SignInState(
            step: SignInStep.resetPassword,
            email: email,
            code: '123456',
            password: password,
          ),
        );
      final errors = <Object>[];
      final sub = cubit.errorStream.listen(errors.add);

      await cubit.submit();
      await pumpEventQueue();

      expect(cubit.state, const SignInState(step: SignInStep.requestReset, email: email));
      expect(errors, [const LocalizedAuthFailedException(AuthFailure.resetIncomplete)]);
      await sub.cancel();
      await cubit.close();
    });
  });

  group('resendCode', () {
    test('mails a new sign-up code and says so', () async {
      when(() => authService.resendSignUpCode(email)).thenAnswer((_) async {});
      final cubit = build()
        ..update(email: email)
        ..goTo(SignInStep.confirmSignUp);
      final signals = <SignInSignal>[];
      final sub = cubit.signalStream.listen(signals.add);

      await cubit.resendCode();
      await pumpEventQueue();

      verify(() => authService.resendSignUpCode(email)).called(1);
      expect(signals, [SignInSignal.codeSent]);
      expect(cubit.state.isBusy, isFalse);
      await sub.cancel();
      await cubit.close();
    });

    test('on the reset step mails a new reset code', () async {
      when(() => authService.sendPasswordResetCode(email)).thenAnswer((_) async {});
      final cubit = build()
        ..update(email: email)
        ..goTo(SignInStep.resetPassword);

      await cubit.resendCode();

      verify(() => authService.sendPasswordResetCode(email)).called(1);
      verifyNever(() => authService.resendSignUpCode(any()));
      await cubit.close();
    });

    test('offline shows "Wymaga internetu" and no signal', () async {
      when(
        () => authService.resendSignUpCode(email),
      ).thenThrow(const AuthFailedException(AuthFailure.offline));
      final cubit = build()
        ..update(email: email)
        ..goTo(SignInStep.confirmSignUp);
      final signals = <SignInSignal>[];
      final errors = <Object>[];
      final signalSub = cubit.signalStream.listen(signals.add);
      final errorSub = cubit.errorStream.listen(errors.add);

      await cubit.resendCode();
      await pumpEventQueue();

      expect(signals, isEmpty);
      expect(errors, [const LocalizedAuthFailedException(AuthFailure.offline)]);
      await signalSub.cancel();
      await errorSub.cancel();
      await cubit.close();
    });
  });
}

/// Collects what cubits report through `addError`.
final class _ErrorObserver(final List<Object> _errors) extends BlocObserver {
  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    _errors.add(error);
    super.onError(bloc, error, stackTrace);
  }
}
