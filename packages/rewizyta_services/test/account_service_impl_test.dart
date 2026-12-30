import 'dart:async';
import 'dart:typed_data';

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

  test('NoopAccountApi is offline', () async {
    const noop = NoopAccountApi();
    final offline = throwsA(
      isA<AccountFailedException>().having((e) => e.failure, 'failure', AccountFailure.offline),
    );

    await expectLater(noop.export(), offline);
    await expectLater(noop.delete(), offline);
  });
}
