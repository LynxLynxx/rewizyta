import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockAccountService() extends Mock implements AccountService;

class _Errors() extends BlocObserver {
  final errors = <Object>[];

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    errors.add(error);
  }
}

void main() {
  const current = 'password-123';
  const next = 'new-password-1';
  const refused = LocalizedAuthFailedException(AuthFailure.invalidCredentials);
  const unconfirmed = LocalizedAuthFailedException(AuthFailure.passwordUnconfirmed);
  const notRun = (isChanged: false, error: null);
  const typed = ChangePasswordState(currentPassword: current, newPassword: next);
  late MockAccountService service;
  late _Errors observer;

  setUp(() {
    service = MockAccountService();
    Bloc.observer = observer = _Errors();
  });

  When<Future<void>> change() => when(
    () => service.changePassword(
      currentPassword: any(named: 'currentPassword'),
      newPassword: any(named: 'newPassword'),
    ),
  );

  void verifyNotSent() => verifyNever(
    () => service.changePassword(
      currentPassword: any(named: 'currentPassword'),
      newPassword: any(named: 'newPassword'),
    ),
  );

  ChangePasswordCubit filled() =>
      ChangePasswordCubit(service)..update(currentPassword: current, newPassword: next);

  ChangePasswordState at(ChangePasswordStatus status, [LocalizedException? failure]) =>
      ChangePasswordState(
        status: status,
        currentPassword: current,
        newPassword: next,
        failure: failure,
      );

  group('S363: when submit is allowed', () {
    for (final (name, currentPassword, newPassword, allowed) in [
      ('no current password', '', next, false),
      ('no new password', current, '', false),
      ('a new one too short', current, 'a' * (minPasswordLength - 1), false),
      ('a new one just long enough', current, 'a' * minPasswordLength, true),
    ]) {
      test(name, () async {
        change().thenAnswer((_) async {});
        final cubit = ChangePasswordCubit(service)
          ..update(currentPassword: currentPassword, newPassword: newPassword);
        addTearDown(cubit.close);

        expect(cubit.state.canSubmit, allowed);
        final outcome = await cubit.submit();

        expect(outcome.isChanged, allowed);
        if (allowed) {
          verify(
            () => service.changePassword(
              currentPassword: currentPassword,
              newPassword: newPassword,
            ),
          ).called(1);
        } else {
          expect(outcome, notRun);
          verifyNotSent();
        }
      });
    }
  });

  group('S364: submit', () {
    blocTest<ChangePasswordCubit, ChangePasswordState>(
      'changed, and nothing may be sent after it',
      build: () => ChangePasswordCubit(service),
      setUp: () => change().thenAnswer((_) async {}),
      seed: () => typed,
      act: (cubit) async {
        expect(await cubit.submit(), (isChanged: true, error: null));
        expect(await cubit.submit(), notRun);
      },
      expect: () => [at(ChangePasswordStatus.saving), at(ChangePasswordStatus.saved)],
      verify: (_) => verify(
        () => service.changePassword(currentPassword: current, newPassword: next),
      ).called(1),
    );

    blocTest<ChangePasswordCubit, ChangePasswordState>(
      'a wrong password stays until the current password is edited',
      build: () => ChangePasswordCubit(service),
      setUp: () => change().thenThrow(const AuthFailedException(AuthFailure.invalidCredentials)),
      seed: () => typed,
      act: (cubit) async {
        expect(await cubit.submit(), (isChanged: false, error: refused));
        expect(cubit.state.isWrongPassword, isTrue);
        cubit
          ..update(newPassword: '${next}2')
          ..update(currentPassword: '${current}4');
      },
      expect: () => [
        at(ChangePasswordStatus.saving),
        at(ChangePasswordStatus.editing, refused),
        at(ChangePasswordStatus.editing, refused).copyWith(newPassword: '${next}2'),
        const ChangePasswordState(currentPassword: '${current}4', newPassword: '${next}2'),
      ],
      errors: () => isEmpty,
    );

    test('passwordUnconfirmed is held, an edit keeps it, a new attempt drops it', () async {
      change().thenAnswer(
        (_) => Future.error(const AuthFailedException(AuthFailure.passwordUnconfirmed)),
      );
      final cubit = filled();
      addTearDown(cubit.close);

      expect(await cubit.submit(), (isChanged: false, error: unconfirmed));
      cubit.update(currentPassword: current);
      expect(cubit.state.failure, unconfirmed);
      expect(cubit.state.isEditing, isTrue);
      expect(observer.errors, isEmpty);

      final states = <ChangePasswordState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      await cubit.submit();
      await pumpEventQueue();
      expect(states.first.failure, isNull);
    });

    test('a bug is reported without its message', () async {
      change().thenAnswer((_) => Future.error(StateError('$current $next')));
      final cubit = filled();
      addTearDown(cubit.close);

      final outcome = await cubit.submit();

      expect(outcome.error, isA<LocalizedUnknownException>());
      expect(cubit.state.status, ChangePasswordStatus.editing);
      expect(observer.errors, hasLength(1));
      expect('${observer.errors.single}', contains('StateError'));
      expect('${observer.errors.single}', isNot(contains(current)));
      expect('${observer.errors.single}', isNot(contains(next)));
    });

    test('a second call while one runs sends nothing', () async {
      final running = Completer<void>();
      change().thenAnswer((_) => running.future);
      final cubit = filled();
      addTearDown(cubit.close);

      final first = cubit.submit();
      expect(await cubit.submit(), notRun);
      running.complete();

      expect((await first).isChanged, isTrue);
      verify(
        () => service.changePassword(currentPassword: current, newPassword: next),
      ).called(1);
    });

    for (final (name, error) in <(String, Object?)>[
      ('success', null),
      ('failure', const AuthFailedException(AuthFailure.offline)),
    ]) {
      test('the outcome arrives after close(): $name', () async {
        final running = Completer<void>();
        change().thenAnswer((_) => running.future);
        final cubit = filled();

        final outcome = cubit.submit();
        await cubit.close();
        error == null ? running.complete() : running.completeError(error);

        expect((await outcome).isChanged, error == null);
        expect((await outcome).error == null, error == null);
      });
    }

    test('toString holds neither password', () {
      final text = typed.toString();

      expect(text, isNot(contains(current)));
      expect(text, isNot(contains(next)));
      expect(text, contains('editing'));
    });
  });
}
