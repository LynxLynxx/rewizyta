import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

/// `sync_state` in memory.
final class FakeSyncStateRepository() implements SyncStateRepository {
  final values = <SyncStateKey, String>{};

  @override
  Future<String?> read(SyncStateKey key) async => values[key];

  @override
  Future<void> write(SyncStateKey key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

OutboxEntry entry(int id, String entity, String entityId) =>
    OutboxEntry(id: id, entity: entity, entityId: entityId, payload: {'id': entityId});

void main() {
  const user = UserSession(userId: 'user-1');
  final serverNow = DateTime.utc(2026, 12, 3, 10, 0, 0, 0, 123);
  final now = DateTime.utc(2026, 12, 3, 11);
  const debounce = Duration(milliseconds: 20);
  const firstRetry = Duration(milliseconds: 40);
  late MockSyncApi api;
  late MockSyncRepository repository;
  late FakeSyncStateRepository syncState;
  late FakeTransactionRunner transaction;
  late UserSessionObserverImpl session;
  late SyncStatusObserverImpl status;
  late MockReportingService reporting;
  late StreamController<bool> online;
  late StreamController<({int count, int? lastId})> outbox;
  late SyncServiceImpl service;

  setUpAll(() {
    registerFallbackValue(<String, List<Map<String, dynamic>>>{});
    registerFallbackValue(entry(0, '', ''));
    registerFallbackValue(<int>[]);
    registerFallbackValue(<int, String>{});
    registerFallbackValue(DateTime(0));
    registerFallbackValue(StackTrace.empty);
  });

  /// Answers `pending` with [pages], one per call, then nothing.
  void outboxPages(List<List<OutboxEntry>> pages) {
    final queue = [...pages];
    when(
      () => repository.pending(
        limit: any(named: 'limit'),
        after: any(named: 'after'),
      ),
    ).thenAnswer((_) async => queue.isEmpty ? [] : queue.removeAt(0));
  }

  SyncServiceImpl build({int batchSize = 500}) => SyncServiceImpl(
    api,
    repository,
    syncState,
    transaction,
    session,
    status,
    reporting,
    online: online.stream,
    batchSize: batchSize,
    debounce: debounce,
    firstRetry: firstRetry,
    maxRetry: firstRetry * 2,
    now: () => now,
  );

  setUp(() {
    api = MockSyncApi();
    repository = MockSyncRepository();
    syncState = FakeSyncStateRepository();
    transaction = FakeTransactionRunner();
    session = UserSessionObserverImpl();
    status = SyncStatusObserverImpl();
    reporting = MockReportingService();
    online = StreamController<bool>.broadcast();
    outbox = StreamController<({int count, int? lastId})>.broadcast();
    outboxPages([]);
    when(() => repository.watchOutbox()).thenAnswer((_) => outbox.stream);
    when(() => repository.acknowledge(any())).thenAnswer((_) async {});
    when(() => repository.recordFailures(any())).thenAnswer((_) async {});
    when(() => repository.applyStale(any())).thenAnswer((_) async => []);
    when(() => repository.applyPulled(any())).thenAnswer((_) async => []);
    when(() => api.push(any())).thenAnswer((_) async => const SyncPushResponse());
    when(() => api.pull(any())).thenAnswer((_) async => SyncPullResponse(serverNow: serverNow));
    when(
      () => reporting.recordError(any(), any(), reason: any(named: 'reason')),
    ).thenAnswer((_) async {});
    service = build();
  });

  tearDown(() async {
    await service.dispose();
    await session.dispose();
    await status.dispose();
    await online.close();
    await outbox.close();
  });

  group('sync', () {
    test('does nothing without a session', () async {
      await service.sync();

      verifyNever(() => api.push(any()));
      verifyNever(() => api.pull(any()));
    });

    test('pushes the outbox by table, acknowledges it, then pulls everything once', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'trades', 't1'), entry(2, 'clients', 'c1'), entry(3, 'clients', 'c2')],
      ]);

      await service.sync();

      verify(
        () => api.push({
          'trades': [
            {'id': 't1'},
          ],
          'clients': [
            {'id': 'c1'},
            {'id': 'c2'},
          ],
        }),
      ).called(1);
      verify(() => repository.acknowledge([1, 2, 3])).called(1);
      verify(() => api.pull(null)).called(1);
      expect(syncState.values[SyncStateKey.lastPulledAt], '2026-12-03T10:00:00.000123Z');
      expect(syncState.values[SyncStateKey.userId], 'user-1');
      expect(service.status, SyncStatus(lastSyncedAt: now));
    });

    test('the next pull asks for what changed since the stored server time', () async {
      session.session = user;
      await service.sync();

      await service.sync();

      verify(() => api.pull(serverNow)).called(1);
    });

    test('pulled rows and the cursor are written in one transaction', () async {
      session.session = user;

      await service.sync();

      verify(() => repository.applyPulled({})).called(1);
      expect(transaction.runs, 1);
    });

    test('pages through the outbox a batch per call', () async {
      service = build(batchSize: 2);
      session.session = user;
      final first = [entry(1, 'clients', 'c1'), entry(2, 'clients', 'c2')];
      outboxPages([
        first,
        [entry(3, 'visits', 'v1')],
      ]);

      await service.sync();

      verify(
        () => repository.pending(limit: 2, after: any(named: 'after', that: isNull)),
      ).called(1);
      verify(() => repository.pending(limit: 2, after: first.last)).called(1);
      verify(() => api.push(any())).called(2);
    });

    test(
      'keeps a rejected row with its error, acknowledges the rest, then stores stale rows',
      () async {
        session.session = user;
        outboxPages([
          [entry(1, 'clients', 'c1'), entry(2, 'clients', 'c2')],
        ]);
        const stale = {
          'clients': [
            {'id': 'c1', 'name': 'Wersja serwera'},
          ],
        };
        when(() => api.push(any())).thenAnswer(
          (_) async => const SyncPushResponse(
            stale: stale,
            rejected: {
              'clients': [RejectedRow(id: 'c2', code: '23514', message: 'check violation')],
            },
          ),
        );

        await service.sync();

        verifyInOrder([
          () => repository.recordFailures({2: '23514: check violation'}),
          () => repository.acknowledge([1]),
          () => repository.applyStale(stale),
        ]);
        expect(service.status.lastError, isNull);
        expect(service.status.lastSyncedAt, now);
      },
    );

    test('a failed push records the failure on every row sent, keeps them and retries', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      when(() => api.push(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

      await service.sync();

      verify(() => repository.recordFailures({1: 'offline'})).called(1);
      verifyNever(() => repository.acknowledge(any()));
      verifyNever(() => api.pull(any()));
      expect(service.status.lastError, SyncFailure.offline);
      expect(service.status.isSyncing, isFalse);

      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      when(() => api.push(any())).thenAnswer((_) async => const SyncPushResponse());
      await untilCalled(() => api.pull(any()));
      await pumpEventQueue();

      verify(() => repository.acknowledge([1])).called(1);
      expect(service.status.lastError, isNull);
    });

    test('a failed pull keeps the cursor', () async {
      session.session = user;
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.server));

      await service.sync();

      expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
      expect(service.status.lastError, SyncFailure.server);
    });

    test('the retry backs off', () async {
      session.session = user;
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

      await service.sync();
      await Future<void>.delayed(firstRetry * 0.5);
      verify(() => api.pull(any())).called(1);

      await Future<void>.delayed(firstRetry);
      verify(() => api.pull(any())).called(1);
      // The second retry waits twice as long.
      await Future<void>.delayed(firstRetry * 0.5);
      verifyNever(() => api.pull(any()));
      await Future<void>.delayed(firstRetry * 2);
      verify(() => api.pull(any())).called(1);
    });

    test('reports skipped rows: a line each and one error', () async {
      session.session = user;
      const error = UnknownEnumValueException(ServiceTypeTemplate, 'heat_pump');
      when(() => repository.applyPulled(any())).thenAnswer(
        (_) async => const [
          SkippedRow(table: 'service_types', id: 's9', error: error),
          SkippedRow(table: 'equipment', id: 'e9', error: error),
        ],
      );

      await service.sync();

      verify(() => reporting.log(any(that: contains('service_types s9')))).called(1);
      verify(() => reporting.log(any(that: contains('equipment e9')))).called(1);
      verify(
        () => reporting.recordError(error, any(), reason: 'sync skipped 2 rows'),
      ).called(1);
      expect(service.status.lastError, isNull);
    });

    test('an unexpected local error is reported and retried', () async {
      session.session = user;
      when(() => repository.applyPulled(any())).thenThrow(StateError('disk full'));

      await service.sync();

      verify(() => reporting.recordError(any(), any(), reason: 'sync')).called(1);
      verify(() => repository.applyPulled(any())).called(1);
      expect(service.status.isSyncing, isFalse);
      await untilCalled(() => repository.applyPulled(any()));
    });

    test('one run at a time: calls during a run ask for exactly one more', () async {
      session.session = user;
      final firstPull = Completer<SyncPullResponse>();
      var pulls = 0;
      when(() => api.pull(any())).thenAnswer((_) {
        pulls++;
        return pulls == 1 ? firstPull.future : Future.value(SyncPullResponse(serverNow: serverNow));
      });

      final first = service.sync();
      await pumpEventQueue();
      expect(service.status.isSyncing, isTrue);
      final second = service.sync();
      final third = service.sync();
      firstPull.complete(SyncPullResponse(serverNow: serverNow));
      await Future.wait([first, second, third]);

      expect(pulls, 2);
      expect(service.status.isSyncing, isFalse);
    });

    test('a session of another account does not sync', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);

      await service.sync();

      verifyNever(() => api.push(any()));
      verifyNever(() => api.pull(any()));
      expect(service.status.lastError, SyncFailure.unauthorized);
    });

    test('a response that arrives after a sign-out is dropped', () async {
      session.session = user;
      final pull = Completer<SyncPullResponse>();
      when(() => api.pull(any())).thenAnswer((_) => pull.future);

      final run = service.sync();
      await pumpEventQueue();
      session.session = null;
      pull.complete(SyncPullResponse(serverNow: serverNow));
      await run;

      verifyNever(() => repository.applyPulled(any()));
      expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
      expect(service.status.isSyncing, isFalse);
    });
  });

  group('triggers', () {
    setUp(() => service.init());

    test('a session at start or a sign-in runs a sync', () async {
      session.session = user;

      await untilCalled(() => api.pull(any()));
    });

    test('the connection returning runs a sync; staying online does not', () async {
      session.session = user;
      await untilCalled(() => api.pull(any()));
      await pumpEventQueue();
      clearInteractions(api);

      online.add(true);
      await pumpEventQueue();
      verifyNever(() => api.pull(any()));

      online
        ..add(false)
        ..add(true);
      await untilCalled(() => api.pull(any()));
    });

    test('a local write runs a sync after the debounce, a count change alone does not', () async {
      session.session = user;
      await untilCalled(() => api.pull(any()));
      await pumpEventQueue();
      clearInteractions(api);

      outbox.add((count: 2, lastId: 7)); // the first value is the baseline
      await Future<void>.delayed(debounce * 2);
      verifyNever(() => api.pull(any()));
      expect(service.status.pendingCount, 2);

      outbox.add((count: 1, lastId: 7)); // an acknowledgement
      await Future<void>.delayed(debounce * 2);
      verifyNever(() => api.pull(any()));

      outbox
        ..add((count: 1, lastId: 8)) // a write replacing the pending entry
        ..add((count: 2, lastId: 9));
      await pumpEventQueue();
      verifyNever(() => api.pull(any()));
      await untilCalled(() => api.pull(any()));
      await Future<void>.delayed(debounce * 2);
      verify(() => api.pull(any())).called(1);
    });

    test('a sign-out stops the triggers and the pending retry', () async {
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));
      session.session = user;
      await untilCalled(() => api.pull(any()));
      await pumpEventQueue();
      outbox.add((count: 0, lastId: null));
      await pumpEventQueue();
      clearInteractions(api);

      session.session = null;
      await pumpEventQueue();
      online
        ..add(false)
        ..add(true);
      outbox.add((count: 1, lastId: 1));
      await Future<void>.delayed(firstRetry * 3);

      verifyNever(() => api.push(any()));
      verifyNever(() => api.pull(any()));
    });

    test('watchStatus follows the outbox count', () async {
      final seen = <int>[];
      final subscription = service.watchStatus().listen((s) => seen.add(s.pendingCount));
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      outbox.add((count: 3, lastId: 3));
      await pumpEventQueue();

      expect(seen, [0, 3]);
    });
  });
}
