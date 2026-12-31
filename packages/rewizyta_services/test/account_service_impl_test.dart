import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

void main() {
  late MockAccountApi api;
  late MockSyncService sync;
  late MockSyncRepository outbox;
  late AccountServiceImpl service;
  final zip = Uint8List.fromList([80, 75, 3, 4]);

  void leaveUnsent(int count) => when(
    outbox.watchOutbox,
  ).thenAnswer((_) => Stream.value((count: count, lastId: count == 0 ? null : count)));

  setUp(() {
    api = MockAccountApi();
    sync = MockSyncService();
    outbox = MockSyncRepository();
    service = AccountServiceImpl(api, sync, outbox);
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
}
