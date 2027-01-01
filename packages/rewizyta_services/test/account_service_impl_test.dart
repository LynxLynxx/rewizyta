import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

/// Stands for any `send` in `any()`.
Future<void> _neverSent() => Future.value();

void main() {
  late MockAccountApi api;
  late MockSyncService sync;
  late MockSyncRepository outbox;
  late MockAuthService auth;
  late MockAnalyticsConsentService analytics;
  late List<String> exportClears;
  late AccountServiceImpl service;
  final zip = Uint8List.fromList([80, 75, 3, 4]);

  void leaveUnsent(int count) =>
      when(
        outbox.watchOutbox,
      ).thenAnswer(
        (_) => Stream.value((count: count, lastId: count == 0 ? null : count, hasRefused: false)),
      );

  setUp(() {
    api = MockAccountApi();
    sync = MockSyncService();
    outbox = MockSyncRepository();
    auth = MockAuthService();
    analytics = MockAnalyticsConsentService();
    exportClears = [];
    service = AccountServiceImpl(
      api,
      sync,
      outbox,
      auth,
      analytics,
      clearExports: () async => exportClears.add('cleared'),
    );
    when(sync.sync).thenAnswer((_) async {});
    when(() => sync.status).thenReturn(const SyncStatus());
    when(() => api.export(clientId: any(named: 'clientId'))).thenAnswer((_) async => zip);
    leaveUnsent(0);
  });

  test('S93: syncs, reads the outbox, then exports', () async {
    expect(await service.fetchExport(clientId: 'c1'), zip);

    verifyInOrder([sync.sync, outbox.watchOutbox, () => api.export(clientId: 'c1')]);
  });

  test('S93: waits for the sync before reading the outbox', () async {
    final syncing = Completer<void>();
    when(sync.sync).thenAnswer((_) => syncing.future);
    leaveUnsent(3);

    final export = service.fetchExport();
    await pumpEventQueue();
    verifyNever(outbox.watchOutbox);
    verifyNever(() => api.export(clientId: any(named: 'clientId')));

    leaveUnsent(0);
    syncing.complete();

    expect(await export, zip);
  });

  test('S93: unsent changes throw with their count and make no export call', () async {
    leaveUnsent(3);

    await expectLater(
      service.fetchExport(),
      throwsA(isA<UnsentChangesException>().having((e) => e.count, 'count', 3)),
    );

    verify(sync.sync).called(1);
    verifyNever(() => api.export(clientId: any(named: 'clientId')));
  });

  test('S93: ignoreUnsent still syncs, then exports', () async {
    leaveUnsent(3);

    expect(await service.fetchExport(ignoreUnsent: true), zip);

    verifyInOrder([sync.sync, () => api.export()]);
  });

  group('redeemPromo', () {
    const code = 'rewi-abcd-1234';
    final paidUntil = DateTime.utc(2027, 3, 31);
    late List<String> calls;

    setUp(() {
      calls = [];
      when(sync.sync).thenAnswer((_) async => calls.add('sync'));
      when(() => api.redeemPromo(code)).thenAnswer((_) async {
        calls.add('redeem');
        return paidUntil;
      });
    });

    test('S257: syncs, calls, syncs again, whatever the outbox holds', () async {
      leaveUnsent(3);

      expect(await service.redeemPromo(code), paidUntil);

      expect(calls, ['sync', 'redeem', 'sync']);
      verifyNever(outbox.watchOutbox);
    });

    test('S257: the call waits for the first sync, the date not for the second', () async {
      final first = Completer<void>();
      final syncs = [first.future, Completer<void>().future];
      when(sync.sync).thenAnswer((_) => syncs.removeAt(0));

      final redeeming = service.redeemPromo(code);
      await pumpEventQueue();
      verifyNever(() => api.redeemPromo(any()));

      first.complete();

      expect(await redeeming, paidUntil);
      expect(syncs, isEmpty);
    });

    final offline = isA<AccountFailedException>().having(
      (e) => e.failure,
      'failure',
      AccountFailure.offline,
    );

    test('a sync longer than 15 s is offline and the code is not sent', () {
      fakeAsync((async) {
        final syncing = Completer<void>();
        when(sync.sync).thenAnswer((_) => syncing.future);
        Object? failure;
        service.redeemPromo(code).then<void>((_) {}, onError: (Object e) => failure = e);

        async.elapse(const Duration(seconds: 14));
        expect(failure, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(failure, offline);

        // The sync ends later: still no call.
        syncing.complete();
        async.flushMicrotasks();
        verifyNever(() => api.redeemPromo(any()));
      });
    });

    test('a sync that found no connection is offline at once and the code is not sent', () {
      fakeAsync((async) {
        when(() => sync.status).thenReturn(const SyncStatus(lastError: SyncFailure.offline));
        Object? failure;
        service.redeemPromo(code).then<void>((_) {}, onError: (Object e) => failure = e);

        async.flushMicrotasks();

        expect(failure, offline);
        expect(async.elapsed, Duration.zero);
        verifyNever(() => api.redeemPromo(any()));
      });
    });

    test('another sync failure does not stop the call', () async {
      when(() => sync.status).thenReturn(const SyncStatus(lastError: SyncFailure.server));

      expect(await service.redeemPromo(code), paidUntil);
    });

    for (final error in const <Exception>[
      PromoRefusedException(PromoRefusal.codeUsed),
      AccountFailedException(AccountFailure.offline),
    ]) {
      test('S257: no second sync after $error', () async {
        when(() => api.redeemPromo(code)).thenAnswer((_) async => throw error);

        await expectLater(service.redeemPromo(code), throwsA(same(error)));
        await pumpEventQueue();

        expect(calls, ['sync']);
      });
    }
  });

  test('S258: NoopAccountApi.redeemPromo is offline', () async {
    await expectLater(
      const NoopAccountApi().redeemPromo('rewi-abcd-1234'),
      throwsA(
        isA<AccountFailedException>().having((e) => e.failure, 'failure', AccountFailure.offline),
      ),
    );
  });

  test('NoopAccountApi is offline', () async {
    const noop = NoopAccountApi();
    final offline = throwsA(
      isA<AccountFailedException>().having((e) => e.failure, 'failure', AccountFailure.offline),
    );

    await expectLater(noop.export(), offline);
    await expectLater(noop.delete(), offline);
  });

  group('account deletion', () {
    const user = UserSession(userId: 'user-1');
    const password = 'password-123';
    const refusedPassword = AuthFailedException(AuthFailure.invalidCredentials);
    const unconfirmed = TypeMatcher<DeletionUnconfirmedException>();
    late List<String> calls;

    /// The marker removals and analytics restores made inside the hold.
    late List<String> held;
    late UserSession? session;
    late AnalyticsConsent consent;
    late bool marker;

    Matcher failsWith(AccountFailure failure) =>
        throwsA(isA<AccountFailedException>().having((e) => e.failure, 'failure', failure));

    /// Records [name] and checks that it runs inside or outside the hold.
    void record(String name, {required bool held}) {
      expect(auth.isHeld, held, reason: '$name, held');
      calls.add(name);
    }

    AccountServiceImpl build({Future<void> Function()? clearExports}) => AccountServiceImpl(
      api,
      sync,
      outbox,
      auth,
      analytics,
      clearExports: clearExports ?? () async => record('clearExports', held: false),
    );

    void answer(AccountFailure? failure) => when(api.delete).thenAnswer((_) async {
      record('delete', held: true);
      if (failure != null) throw AccountFailedException(failure);
    });

    void refusePassword() => when(
      () => auth.reauthenticate(any()),
    ).thenAnswer((_) async => throw refusedPassword);

    void verifyNotWiped() {
      expect(calls, isNot(contains('signOut')));
      expect(calls, isNot(contains('wipe')));
      expect(calls, isNot(contains('clearExports')));
    }

    setUpAll(() => registerFallbackValue(_neverSent));

    setUp(() {
      calls = [];
      held = [];
      session = user;
      consent = AnalyticsConsent.granted;
      marker = false;
      when(() => auth.session).thenAnswer((_) => session);
      when(() => auth.email).thenReturn('jan@example.com');
      when(() => auth.reauthenticate(any())).thenAnswer((_) async {
        record('reauthenticate', held: false);
      });
      when(auth.signOut).thenAnswer((_) async => record('signOut', held: false));
      when(() => analytics.consent).thenAnswer((_) => consent);
      when(() => analytics.setGranted(granted: any(named: 'granted'))).thenAnswer((call) async {
        final granted = call.namedArguments[#granted] as bool;
        calls.add('analytics $granted');
        if (granted && auth.isHeld) held.add('restore');
        consent = granted ? AnalyticsConsent.granted : AnalyticsConsent.refused;
      });
      // As the real service: no session, no marker to read.
      when(sync.isDeletionSent).thenAnswer((_) async => session != null && marker);
      when(() => sync.sendDeletion(any())).thenAnswer((call) async {
        record('marker', held: true);
        marker = true;
        await (call.positionalArguments.single as Future<void> Function())();
      });
      when(sync.forgetDeletion).thenAnswer((_) async {
        calls.add('forget');
        if (auth.isHeld) held.add('forget');
        marker = false;
      });
      when(sync.wipeDeletedAccount).thenAnswer((_) async => record('wipe', held: false));
      answer(null);
      service = build();
    });

    Future<void> delete([String typed = password]) => service.deleteAccount(password: typed);

    test('S313: the order of all calls', () async {
      await delete();

      expect(calls, [
        'reauthenticate',
        'analytics false',
        'marker',
        'delete',
        'signOut',
        'wipe',
        'clearExports',
      ]);
      verify(() => auth.reauthenticate(password)).called(1);
    });

    for (final answer in [AnalyticsConsent.refused, AnalyticsConsent.undecided]) {
      test('an analytics answer of ${answer.name} is left alone', () async {
        consent = answer;

        await delete();

        verifyNever(() => analytics.setGranted(granted: any(named: 'granted')));
      });
    }

    test('completes when clearing the exports throws', () async {
      service = build(clearExports: () async => throw StateError('no directory'));

      await delete();

      expect(calls, contains('wipe'));
    });

    test('without a session nothing happens', () async {
      session = null;

      await expectLater(delete(), failsWith(AccountFailure.unauthorized));

      expect(calls, isEmpty);
    });

    test('without an e-mail nothing happens', () async {
      when(() => auth.email).thenReturn(null);

      await expectLater(delete(), failsWith(AccountFailure.unauthorized));

      expect(calls, isEmpty);
    });

    test("another account's session after the analytics answer sends nothing", () async {
      when(() => analytics.setGranted(granted: false)).thenAnswer((_) async {
        session = const UserSession(userId: 'user-2');
      });

      await expectLater(delete(), failsWith(AccountFailure.unauthorized));

      verifyNever(() => sync.sendDeletion(any()));
      verifyNever(() => analytics.setGranted(granted: true));
    });

    test("another account's session after the sign-in changes nothing", () async {
      when(() => auth.reauthenticate(any())).thenAnswer((_) async {
        session = const UserSession(userId: 'user-2');
      });

      await expectLater(delete(), failsWith(AccountFailure.unauthorized));

      verifyNever(() => analytics.setGranted(granted: any(named: 'granted')));
      verifyNever(() => sync.sendDeletion(any()));
    });

    test("another account's session once the hold starts sends nothing", () async {
      auth.onHold = () => session = const UserSession(userId: 'user-2');

      await expectLater(delete(), failsWith(AccountFailure.unauthorized));

      verifyNever(() => sync.sendDeletion(any()));
      verifyNever(() => analytics.setGranted(granted: true));
    });

    group('one at a time', () {
      late Completer<void> release;

      /// The first request waits for [release]; a second one gets `unauthorized`.
      setUp(() {
        release = Completer<void>();
        var requests = 0;
        when(api.delete).thenAnswer((_) async {
          if (++requests > 1) {
            throw const AccountFailedException(AccountFailure.unauthorized);
          }
          await release.future;
        });
        when(
          () => auth.changePassword(
            currentPassword: any(named: 'currentPassword'),
            newPassword: any(named: 'newPassword'),
          ),
        ).thenAnswer((_) async {});
        // Someone else is signed in by the time the queued call runs.
        when(
          auth.signOut,
        ).thenAnswer((_) async => session = const UserSession(userId: 'user-2'));
      });

      test('a second deletion waits, sends nothing and ends as deleted', () async {
        final first = delete();
        final second = delete();
        await pumpEventQueue();
        release.complete();
        await first;
        await second;

        verify(api.delete).called(1);
        verify(() => auth.reauthenticate(any())).called(1);
        verifyNever(sync.forgetDeletion);
      });

      test('after a deletion, a call without a session is still refused', () async {
        release.complete();
        await delete();
        session = null;

        await expectLater(delete(), failsWith(AccountFailure.unauthorized));
      });

      test('a deletion queued after a new sign-in does not end as an earlier one did', () async {
        // The first deletion ends on a 401, read as deleted.
        final answers = [AccountFailure.offline, AccountFailure.unauthorized];
        when(api.delete).thenAnswer(
          (_) async => throw AccountFailedException(answers.removeAt(0)),
        );
        await expectLater(delete(), throwsA(unconfirmed));
        await delete();
        // The same user id has a session again.
        session = user;
        when(() => auth.reauthenticate(any())).thenAnswer((_) async => session = null);

        final first = expectLater(delete(), failsWith(AccountFailure.unauthorized));
        final second = expectLater(delete(), failsWith(AccountFailure.unauthorized));

        await first;
        await second;
        verify(api.delete).called(2);
      });

      test('a deletion asked for while the phone is being cleared ends as deleted', () async {
        release.complete();
        Future<void>? late;
        when(auth.signOut).thenAnswer((_) async {
          late = delete();
          session = null;
        });

        await delete();
        await late;

        verify(api.delete).called(1);
      });

      test("after a deletion, another account's deletion reaches the server", () async {
        release.complete();
        await delete();

        // The wipe removed the first marker. The stub refuses a second request,
        // which shows that it was made.
        marker = false;
        await expectLater(delete(), failsWith(AccountFailure.unauthorized));

        verify(api.delete).called(2);
      });

      test('a queued deletion while the deleted account still has a session is sent', () async {
        release.complete();
        var attempts = 0;
        when(sync.wipeDeletedAccount).thenAnswer((_) async {
          if (++attempts == 1) throw StateError('database');
        });
        when(auth.signOut).thenAnswer((_) async {});

        final first = expectLater(delete(), throwsStateError);
        final second = delete();

        // The second asks the server, which no longer knows the user.
        await first;
        await second;
        verify(api.delete).called(2);
      });

      test('a password change waits for the deletion and keeps the marker', () async {
        final deletion = delete();
        final change = expectLater(
          service.changePassword(currentPassword: password, newPassword: 'new-password'),
          throwsA(isA<AuthFailedException>().having((e) => e.failure, 'f', AuthFailure.unknown)),
        );
        await pumpEventQueue();
        expect(marker, isTrue);
        release.complete();
        await deletion;
        await change;

        verifyNever(sync.forgetDeletion);
      });

      test('a failed turn does not stop the next one', () async {
        release.complete();
        var attempts = 0;
        when(() => auth.reauthenticate(any())).thenAnswer((_) async {
          if (++attempts == 1) throw refusedPassword;
        });

        final first = expectLater(delete(), throwsA(refusedPassword));
        final second = delete();

        await first;
        await second;
        verify(api.delete).called(1);
      });
    });

    test('S314: a wrong password on the first attempt changes nothing', () async {
      refusePassword();

      await expectLater(delete(), throwsA(refusedPassword));

      expect(calls, isEmpty);
      expect(session, user);
      expect(consent, AnalyticsConsent.granted);
      verifyNever(() => sync.sendDeletion(any()));
    });

    for (final failure in [AccountFailure.offline, AccountFailure.server]) {
      for (final wasSent in [false, true]) {
        test('S315: ${failure.name} (sent before: $wasSent) is unconfirmed', () async {
          marker = wasSent;
          answer(failure);

          await expectLater(delete(), throwsA(unconfirmed));

          expect(marker, isTrue);
          expect(consent, AnalyticsConsent.refused);
          expect(calls, isNot(contains('forget')));
          verifyNotWiped();
        });
      }
    }

    test('S315: an unexpected error from the sent request is unconfirmed', () async {
      when(api.delete).thenAnswer((_) => Future.error(StateError('parse')));

      await expectLater(delete(), throwsA(unconfirmed));

      expect(marker, isTrue);
      verifyNotWiped();
    });

    group('S316: after an unconfirmed attempt', () {
      setUp(() async {
        answer(AccountFailure.offline);
        await expectLater(delete(), throwsA(unconfirmed));
        calls.clear();
      });

      test('success ends as deleted', () async {
        answer(null);

        await delete();

        expect(calls, containsAllInOrder(['delete', 'signOut', 'wipe', 'clearExports']));
      });

      test('unauthorized ends as deleted', () async {
        answer(AccountFailure.unauthorized);

        await delete();

        expect(calls, containsAllInOrder(['delete', 'signOut', 'wipe', 'clearExports']));
        expect(calls, isNot(contains('forget')));
      });

      test('the same password refused ends as deleted', () async {
        refusePassword();

        await delete();

        expect(calls, ['signOut', 'wipe', 'clearExports']);
      });

      test('the same password refused after a sync showed the account is not', () async {
        when(() => auth.reauthenticate(any())).thenAnswer((_) {
          marker = false;
          return Future.error(refusedPassword);
        });

        await expectLater(delete(), throwsA(refusedPassword));

        verifyNotWiped();
      });

      test('the same password refused after the session ended is deleted', () async {
        when(() => auth.reauthenticate(any())).thenAnswer((_) {
          session = null;
          return Future.error(refusedPassword);
        });

        await delete();

        expect(calls, ['signOut', 'wipe', 'clearExports']);
      });

      test("the same password refused under another account's session is not", () async {
        when(() => auth.reauthenticate(any())).thenAnswer((_) {
          session = const UserSession(userId: 'user-2');
          return Future.error(refusedPassword);
        });

        await expectLater(delete(), throwsA(refusedPassword));

        verifyNotWiped();
      });

      test('another refused password is wrong, and the kept one still counts', () async {
        refusePassword();

        await expectLater(delete('other-password'), throwsA(refusedPassword));
        verifyNotWiped();

        await delete();
        expect(calls, contains('wipe'));
      });

      test('a sign-in that failed otherwise is thrown', () async {
        const offline = AuthFailedException(AuthFailure.offline);
        when(() => auth.reauthenticate(any())).thenAnswer((_) async => throw offline);

        await expectLater(delete(), throwsA(offline));

        verifyNotWiped();
        expect(marker, isTrue);
      });

      test('a refusal drops the kept password', () async {
        answer(AccountFailure.notFound);
        await expectLater(delete(), failsWith(AccountFailure.notFound));
        marker = true;
        refusePassword();

        await expectLater(delete(), throwsA(refusedPassword));

        verifyNotWiped();
      });
    });

    test('S317: after a restart a refused password is a wrong password', () async {
      marker = true;
      refusePassword();

      await expectLater(delete(), throwsA(refusedPassword));

      expect(marker, isTrue);
      expect(calls, isEmpty);
    });

    for (final (failure, wasSent) in [
      (AccountFailure.unauthorized, false),
      (AccountFailure.reauthenticationRequired, false),
      (AccountFailure.reauthenticationRequired, true),
      (AccountFailure.notFound, false),
      (AccountFailure.notFound, true),
    ]) {
      for (final before in [AnalyticsConsent.granted, AnalyticsConsent.refused]) {
        test('S318: ${failure.name} (sent before: $wasSent, analytics ${before.name}) '
            'is refused', () async {
          marker = wasSent;
          consent = before;
          answer(failure);

          await expectLater(delete(), failsWith(failure));

          expect(marker, isFalse);
          expect(consent, before);
          expect(held, ['forget', if (before == AnalyticsConsent.granted) 'restore']);
          verifyNotWiped();
        });
      }
    }

    test('S318: a failing forgetDeletion keeps the exception and restores analytics', () async {
      answer(AccountFailure.notFound);
      when(sync.forgetDeletion).thenAnswer((_) async => throw StateError('locked'));

      await expectLater(delete(), failsWith(AccountFailure.notFound));

      expect(consent, AnalyticsConsent.granted);
    });

    test('S318: a failing analytics restore keeps the exception', () async {
      answer(AccountFailure.notFound);
      when(
        () => analytics.setGranted(granted: true),
      ).thenAnswer((_) async => throw StateError('locked'));

      await expectLater(delete(), failsWith(AccountFailure.notFound));

      expect(marker, isFalse);
    });

    test('S319: the analytics answer cannot be stored: nothing is sent', () async {
      when(
        () => analytics.setGranted(granted: false),
      ).thenAnswer((_) async => throw StateError('locked'));

      await expectLater(delete(), throwsStateError);

      verifyNever(() => sync.sendDeletion(any()));
      verifyNever(api.delete);
      verify(() => analytics.setGranted(granted: true)).called(1);
    });

    for (final wasSent in [false, true]) {
      for (final error in <Object>[
        StateError('locked'),
        const AccountFailedException(AccountFailure.unauthorized),
      ]) {
        test('S319: the marker is not stored ($error, sent before: $wasSent): '
            'nothing is sent or deleted', () async {
          marker = wasSent;
          when(() => sync.sendDeletion(any())).thenAnswer((_) => Future.error(error));

          await expectLater(delete(), throwsA(same(error)));

          verifyNever(api.delete);
          verifyNever(sync.forgetDeletion);
          expect(consent, AnalyticsConsent.granted);
          verifyNotWiped();
        });
      }
    }

    group('changePassword', () {
      const newPassword = 'an even longer password';

      setUp(() async {
        answer(AccountFailure.offline);
        await expectLater(delete(), throwsA(unconfirmed));
        calls.clear();
      });

      void answerChange(AuthFailure? failure) =>
          when(
            () => auth.changePassword(currentPassword: password, newPassword: newPassword),
          ).thenAnswer((_) async {
            if (failure != null) throw AuthFailedException(failure);
          });

      Future<void> change() =>
          service.changePassword(currentPassword: password, newPassword: newPassword);

      for (final failure in [null, AuthFailure.passwordUnconfirmed]) {
        test('S320: ${failure?.name ?? 'success'} drops the marker and the password', () async {
          answerChange(failure);

          await expectLater(
            change(),
            failure == null ? completes : throwsA(isA<AuthFailedException>()),
          );
          expect(marker, isFalse);

          // The old password, now refused, does not count as deleted, even with
          // a marker.
          marker = true;
          refusePassword();
          await expectLater(delete(), throwsA(refusedPassword));
          verifyNotWiped();
        });
      }

      test('S320: a refused change keeps both', () async {
        answerChange(AuthFailure.invalidCredentials);

        await expectLater(change(), throwsA(isA<AuthFailedException>()));

        expect(marker, isTrue);
        verifyNever(sync.forgetDeletion);
      });

      test('a failing forgetDeletion leaves a successful change successful', () async {
        answerChange(null);
        when(sync.forgetDeletion).thenAnswer((_) async => throw StateError('locked'));

        await expectLater(change(), completes);
      });
    });
  });
}
