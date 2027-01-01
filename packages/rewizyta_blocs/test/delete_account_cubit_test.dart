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
  const word = 'SŁOWO';
  const password = 'password-123';
  const refused = LocalizedAuthFailedException(AuthFailure.invalidCredentials);
  const notRun = (isDeleted: false, error: null);
  late MockAccountService service;
  late _Errors observer;

  setUp(() {
    service = MockAccountService();
    Bloc.observer = observer = _Errors();
    when(() => service.deleteAccount(password: any(named: 'password'))).thenAnswer((_) async {});
  });

  DeleteAccountCubit filled({String typed = password, String typedWord = 'slowo'}) =>
      DeleteAccountCubit(service)
        ..init(word: word)
        ..update(password: typed, word: typedWord);

  void verifyNotSent() =>
      verifyNever(() => service.deleteAccount(password: any(named: 'password')));

  group('S323: when submit is allowed', () {
    for (final (name, typed, typedWord, allowed) in [
      ('no password', '', word, false),
      ('no word', password, '', false),
      ('a wrong word', password, 'slow', false),
      ('the word itself', password, word, true),
      ('lower case', password, 'słowo', true),
      ('spaces around it', password, '  SŁOWO ', true),
      ('no Polish letters', password, 'slowo', true),
    ]) {
      test(name, () async {
        final cubit = filled(typed: typed, typedWord: typedWord);
        addTearDown(cubit.close);

        expect(cubit.state.canSubmit, allowed);
        final outcome = await cubit.submit();

        expect(outcome.isDeleted, allowed);
        if (allowed) {
          verify(() => service.deleteAccount(password: password)).called(1);
        } else {
          expect(outcome, notRun);
          verifyNotSent();
        }
      });
    }

    test('not before the word to type is known', () async {
      final cubit = DeleteAccountCubit(service)..update(password: password);
      addTearDown(cubit.close);

      expect(cubit.state.canSubmit, isFalse);
      expect(await cubit.submit(), notRun);
      verifyNotSent();
    });
  });

  group('S324: submit', () {
    const typed = DeleteAccountState(expectedWord: word, password: password, word: 'slowo');
    DeleteAccountState at(DeleteAccountStatus status, [LocalizedException? failure]) =>
        DeleteAccountState(
          status: status,
          expectedWord: word,
          password: password,
          word: 'slowo',
          failure: failure,
        );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'deleted, and nothing may be sent after it',
      build: () => DeleteAccountCubit(service),
      seed: () => typed,
      act: (cubit) async {
        expect(await cubit.submit(), (isDeleted: true, error: null));
        expect(await cubit.submit(), notRun);
      },
      expect: () => [at(DeleteAccountStatus.deleting), at(DeleteAccountStatus.deleted)],
      verify: (_) => verify(() => service.deleteAccount(password: password)).called(1),
    );

    blocTest<DeleteAccountCubit, DeleteAccountState>(
      'a wrong password stays under the field until the password is edited',
      build: () => DeleteAccountCubit(service),
      setUp: () => when(() => service.deleteAccount(password: password)).thenThrow(
        const AuthFailedException(AuthFailure.invalidCredentials),
      ),
      seed: () => typed,
      act: (cubit) async {
        expect(await cubit.submit(), (isDeleted: false, error: refused));
        expect(cubit.state.isWrongPassword, isTrue);
        cubit
          ..update(word: 'slowo ')
          ..update(password: '${password}4');
      },
      expect: () => [
        at(DeleteAccountStatus.deleting),
        at(DeleteAccountStatus.editing, refused),
        at(DeleteAccountStatus.editing, refused).copyWith(word: 'slowo '),
        const DeleteAccountState(expectedWord: word, password: '${password}4', word: 'slowo '),
      ],
      errors: () => isEmpty,
    );

    for (final (name, error, failure) in <(String, Object, LocalizedException)>[
      (
        'an unconfirmed deletion',
        const DeletionUnconfirmedException(),
        const LocalizedDeletionUnconfirmedException(),
      ),
      (
        'a refusal of the server',
        const AccountFailedException(AccountFailure.server),
        const LocalizedAccountFailedException(AccountFailure.server),
      ),
    ]) {
      test('$name: the failure is held, an edit keeps it, a new attempt drops it', () async {
        when(
          () => service.deleteAccount(password: password),
        ).thenAnswer((_) => Future.error(error));
        final cubit = filled();
        addTearDown(cubit.close);

        expect(await cubit.submit(), (isDeleted: false, error: failure));
        expect(cubit.state.isWrongPassword, isFalse);
        cubit.update(password: password);
        expect(cubit.state.failure, failure);
        expect(cubit.state.isEditing, isTrue);
        expect(observer.errors, isEmpty);

        final states = <DeleteAccountState>[];
        final subscription = cubit.stream.listen(states.add);
        addTearDown(subscription.cancel);
        await cubit.submit();
        await pumpEventQueue();
        expect(states.first.failure, isNull);
      });
    }

    for (final error in <Object>[StateError('bug'), Exception('bug')]) {
      test('${error.runtimeType} leaves deleting and is reported', () async {
        when(
          () => service.deleteAccount(password: password),
        ).thenAnswer((_) => Future.error(error));
        final cubit = filled();
        addTearDown(cubit.close);

        final outcome = await cubit.submit();

        expect(outcome.error, isA<LocalizedUnknownException>());
        expect(cubit.state.status, DeleteAccountStatus.editing);
        expect(observer.errors, [error]);
      });
    }

    test('a second call while one runs sends nothing', () async {
      final running = Completer<void>();
      when(() => service.deleteAccount(password: password)).thenAnswer((_) => running.future);
      final cubit = filled();
      addTearDown(cubit.close);

      final first = cubit.submit();
      expect(await cubit.submit(), notRun);
      running.complete();

      expect((await first).isDeleted, isTrue);
      verify(() => service.deleteAccount(password: password)).called(1);
    });

    for (final (name, error, isDeleted) in <(String, Object?, bool)>[
      ('success', null, true),
      ('failure', const DeletionUnconfirmedException(), false),
      ('a bug', StateError('bug'), false),
    ]) {
      test('the outcome arrives after close(): $name', () async {
        final running = Completer<void>();
        when(() => service.deleteAccount(password: password)).thenAnswer((_) => running.future);
        final cubit = filled();

        final outcome = cubit.submit();
        await cubit.close();
        error == null ? running.complete() : running.completeError(error);

        expect((await outcome).isDeleted, isDeleted);
        expect((await outcome).error == null, isDeleted);
      });
    }
  });

  test('S325: toString holds neither the password nor the word', () async {
    when(() => service.deleteAccount(password: any(named: 'password'))).thenThrow(
      StateError('secret-pass'),
    );
    final cubit = filled(typed: 'secret-pass', typedWord: 'słowo');
    addTearDown(cubit.close);
    await cubit.submit();

    final text = cubit.state.toString();

    expect(text, isNot(contains('secret-pass')));
    expect(text.toLowerCase(), isNot(contains('słowo')));
    expect(text, contains('editing'));
  });
}
