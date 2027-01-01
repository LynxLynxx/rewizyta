import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

const nothingApplied = AppliedRows(skipped: [], equipmentIds: {});

OutboxEntry entry(int id, String entity, String entityId) =>
    OutboxEntry(id: id, entity: entity, entityId: entityId, payload: {'id': entityId});

void main() {
  const user = UserSession(userId: 'user-1');
  final serverNow = DateTime.utc(2026, 12, 3, 10, 0, 0, 0, 123);
  final now = DateTime.utc(2026, 12, 3, 11);
  // The service's defaults.
  const debounce = Duration(seconds: 2);
  const firstRetry = Duration(seconds: 5);
  const maxRetry = Duration(seconds: 20);
  late MockSyncApi api;
  late MockSyncRepository repository;
  late FakeSyncStateRepository syncState;
  late FakeTransactionRunner transaction;
  late MockVisitsRepository visits;
  late MockEquipmentRepository equipment;
  late MockServiceTypesRepository serviceTypes;
  late MockCatalogService catalog;
  late MockDevicesService devices;
  late UserSessionObserverImpl session;
  late SyncStatusObserverImpl status;
  late MockReportingService reporting;
  late StreamController<bool> online;
  late StreamController<({int count, int? lastId, bool hasRefused})> outbox;
  late SyncServiceImpl service;
  bool? wipedInTransaction;

  setUpAll(() {
    registerFallbackValue(<String, List<Map<String, dynamic>>>{});
    registerFallbackValue(<String, List<String>>{});
    registerFallbackValue(<String>[]);
    registerFallbackValue(entry(0, '', ''));
    registerFallbackValue(<int>[]);
    registerFallbackValue(<int, String>{});
    registerFallbackValue(DateTime(0));
    registerFallbackValue(StackTrace.empty);
    registerFallbackValue(SyncStateKey.userId);
    registerFallbackValue(
      Equipment(id: '', clientId: '', serviceTypeId: '', createdAt: now, updatedAt: now),
    );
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

  SyncServiceImpl build({
    int batchSize = 500,
    Duration wipeRetry = const Duration(seconds: 1),
  }) => SyncServiceImpl(
    api,
    repository,
    syncState,
    transaction,
    visits,
    equipment,
    serviceTypes,
    catalog,
    devices,
    session,
    status,
    reporting,
    online: online.stream,
    batchSize: batchSize,
    maxRetry: maxRetry,
    wipeRetry: wipeRetry,
    now: () => now,
  );

  setUp(() {
    api = MockSyncApi();
    repository = MockSyncRepository();
    transaction = FakeTransactionRunner();
    visits = MockVisitsRepository();
    equipment = MockEquipmentRepository();
    serviceTypes = MockServiceTypesRepository();
    catalog = MockCatalogService();
    when(catalog.isUntouched).thenAnswer((_) async => false);
    when(() => catalog.recordPurged(any())).thenAnswer((_) async {});
    when(() => catalog.recreateServiceTypes(any())).thenAnswer((_) async {});
    devices = MockDevicesService();
    when(() => devices.applyPurged(any())).thenAnswer((_) async {});
    syncState = FakeSyncStateRepository(transaction: transaction);
    session = UserSessionObserverImpl();
    status = SyncStatusObserverImpl();
    reporting = MockReportingService();
    online = StreamController<bool>.broadcast();
    outbox = StreamController<({int count, int? lastId, bool hasRefused})>.broadcast();
    outboxPages([]);
    when(() => repository.watchOutbox()).thenAnswer((_) => outbox.stream);
    when(() => repository.acknowledge(any())).thenAnswer((_) async {});
    when(() => repository.recordFailures(any())).thenAnswer((_) async {});
    when(() => repository.applyStale(any())).thenAnswer((_) async => nothingApplied);
    when(() => repository.applyPulled(any())).thenAnswer((_) async => nothingApplied);
    when(() => repository.applyPurged(any())).thenAnswer((_) async => const PurgedRows());
    wipedInTransaction = null;
    when(() => repository.wipe()).thenAnswer((_) async {
      wipedInTransaction = transaction.isRunning;
      syncState.values.clear();
    });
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
      expect(service.status, const SyncStatus(restoredUserId: 'user-1'));
    });

    test('a first pull without a catalogue copies nothing: the first-run screen does', () async {
      session.session = user;
      when(catalog.isUntouched).thenAnswer((_) async => true);

      await service.sync();

      // The service types stay as pulled (none) and nothing is queued.
      verifyNever(catalog.ensureDefaults);
      verifyNever(() => catalog.copyDefaults(any()));
      expect(service.status.needsOnboarding, isTrue);
      expect(service.status.lastError, isNull);
    });

    test('the next pull asks for what changed since the stored server time', () async {
      session.session = user;
      await service.sync();

      await service.sync();

      verify(() => api.pull(serverNow)).called(1);
    });

    test('stores the pulled rows and the cursor in one transaction', () async {
      session.session = user;
      var appliedInTransaction = false;
      when(() => repository.applyPulled(any())).thenAnswer((_) async {
        appliedInTransaction = transaction.isRunning;
        return nothingApplied;
      });

      await service.sync();

      expect(appliedInTransaction, isTrue);
      expect(syncState.inTransaction[SyncStateKey.lastPulledAt], isTrue);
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
        () => repository.pending(
          limit: 2,
          after: any(named: 'after', that: isNull),
        ),
      ).called(1);
      verify(() => repository.pending(limit: 2, after: first.last)).called(1);
      verify(() => api.push(any())).called(2);
    });

    test('keeps a rejected row with its error, acknowledges the rest, then stores stale rows, '
        'all in one transaction', () async {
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
      final inTransaction = <bool>[];
      when(() => repository.recordFailures(any())).thenAnswer((_) async {
        inTransaction.add(transaction.isRunning);
      });
      when(() => repository.acknowledge(any())).thenAnswer((_) async {
        inTransaction.add(transaction.isRunning);
      });
      when(() => repository.applyStale(any())).thenAnswer((_) async {
        inTransaction.add(transaction.isRunning);
        return nothingApplied;
      });

      await service.sync();

      verifyInOrder([
        () => repository.recordFailures({2: '23514: check violation'}),
        () => repository.acknowledge([1]),
        () => repository.applyStale(stale),
      ]);
      expect(inTransaction, [true, true, true]);
      expect(service.status.lastError, isNull);
    });

    test('a failed push records nothing on the rows sent, keeps them, still pulls, '
        'and retries', () {
      fakeAsync((async) {
        session.session = user;
        outboxPages([
          [entry(1, 'clients', 'c1')],
        ]);
        when(() => api.push(any())).thenThrow(const SyncFailedException(SyncFailure.server));

        unawaited(service.sync());
        async.flushMicrotasks();

        verifyNever(() => repository.recordFailures(any()));
        verifyNever(() => repository.acknowledge(any()));
        verify(() => api.pull(null)).called(1);
        expect(service.status.lastError, SyncFailure.server);

        outboxPages([
          [entry(1, 'clients', 'c1')],
        ]);
        when(() => api.push(any())).thenAnswer((_) async => const SyncPushResponse());
        async.elapse(firstRetry);

        verify(() => repository.acknowledge([1])).called(1);
        expect(service.status.lastError, isNull);
      });
    });

    test('a push that fails on a later page keeps the earlier pages acknowledged', () async {
      service = build(batchSize: 1);
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
        [entry(2, 'clients', 'c2')],
      ]);
      var pushes = 0;
      when(() => api.push(any())).thenAnswer((_) async {
        if (pushes++ == 1) throw const SyncFailedException(SyncFailure.server);
        return const SyncPushResponse();
      });

      await service.sync();

      verify(() => repository.acknowledge([1])).called(1);
      verifyNever(() => repository.recordFailures({2: 'server'}));
      verifyNever(() => repository.acknowledge([2]));
      verify(() => api.pull(null)).called(1);
      expect(service.status.lastError, SyncFailure.server);
    });

    test("a failed push and a failed pull: the pull's failure shows, and nothing is "
        'recorded on the rows', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      when(() => api.push(any())).thenThrow(const SyncFailedException(SyncFailure.server));
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

      await service.sync();

      verifyNever(() => repository.recordFailures(any()));
      expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
      expect(service.status.lastError, SyncFailure.offline);
    });

    test('a failed pull keeps the cursor', () async {
      session.session = user;
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

      await service.sync();

      expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
      expect(service.status.lastError, SyncFailure.offline);
      expect(service.status.isSyncing, isFalse);
    });

    test('a failed run retries after 5 s, doubling up to the cap', () {
      fakeAsync((async) {
        session.session = user;
        when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

        unawaited(service.sync());
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);

        for (final delay in [firstRetry, firstRetry * 2, firstRetry * 4, maxRetry, maxRetry]) {
          async.elapse(delay - const Duration(milliseconds: 1));
          verifyNever(() => api.pull(any()));
          async.elapse(const Duration(milliseconds: 1));
          verify(() => api.pull(any())).called(1);
        }
      });
    });

    group('due dates of the equipment the stored rows touch', () {
      final lastVisit = DateTime.utc(2026, 11, 2);

      /// Equipment e1 with a cache from before [lastVisit]; records whether
      /// each save of the recomputed row ran inside the transaction.
      List<bool> staleEquipment({DateTime? updatedAt}) {
        final savedInTransaction = <bool>[];
        when(() => equipment.find('e1')).thenAnswer(
          (_) async => Equipment(
            id: 'e1',
            clientId: 'c1',
            serviceTypeId: 's1',
            lastVisitAt: DateTime.utc(2025, 11, 2),
            nextDueAt: DateTime.utc(2026, 11, 2),
            createdAt: now,
            updatedAt: updatedAt ?? now.subtract(const Duration(days: 1)),
          ),
        );
        when(() => serviceTypes.find('s1')).thenAnswer(
          (_) async => ServiceType(
            id: 's1',
            name: 'Przegląd',
            cycleMonths: 12,
            createdAt: now,
            updatedAt: now,
          ),
        );
        when(() => visits.lastDoneAt('e1')).thenAnswer((_) async => lastVisit);
        when(() => equipment.upsert(any())).thenAnswer((_) async {
          savedInTransaction.add(transaction.isRunning);
        });
        return savedInTransaction;
      }

      Equipment saved() =>
          verify(() => equipment.upsert(captureAny())).captured.single as Equipment;

      test("are recomputed after a pull, in the pull's transaction", () async {
        session.session = user;
        final savedInTransaction = staleEquipment();
        when(() => repository.applyPulled(any())).thenAnswer(
          (_) async => const AppliedRows(skipped: [], equipmentIds: {'e1'}),
        );

        await service.sync();

        final row = saved();
        expect((row.lastVisitAt, row.nextDueAt), (lastVisit, DateTime.utc(2027, 11, 2)));
        expect(savedInTransaction, [true]);
      });

      test("are recomputed after stale rows, in the push's transaction", () async {
        session.session = user;
        outboxPages([
          [entry(1, 'equipment', 'e1')],
        ]);
        final savedInTransaction = staleEquipment();
        when(() => repository.applyStale(any())).thenAnswer(
          (_) async => const AppliedRows(skipped: [], equipmentIds: {'e1'}),
        );

        await service.sync();

        expect(saved().nextDueAt, DateTime.utc(2027, 11, 2));
        expect(savedInTransaction, [true]);
      });

      test(
        'are never recomputed for equipment whose history a pull skipped, then or later',
        () async {
          session.session = user;
          staleEquipment();
          var pulls = 0;
          when(() => repository.applyPulled(any())).thenAnswer(
            (_) async => pulls++ == 0
                ? const AppliedRows(skipped: [], equipmentIds: {}, incompleteEquipmentIds: {'e1'})
                // A later pull writes the equipment row alone (a label edit).
                : const AppliedRows(skipped: [], equipmentIds: {'e1'}),
          );

          await service.sync();
          await service.sync();

          verifyNever(() => equipment.upsert(any()));
          expect(syncState.values[SyncStateKey.incompleteEquipment], '["e1"]');
        },
      );

      test('a row stamped ahead of this clock is stamped just after it, never behind', () async {
        session.session = user;
        final ahead = now.add(const Duration(minutes: 3));
        staleEquipment(updatedAt: ahead);
        when(() => repository.applyPulled(any())).thenAnswer(
          (_) async => const AppliedRows(skipped: [], equipmentIds: {'e1'}),
        );

        await service.sync();

        expect(saved().updatedAt, ahead.add(const Duration(microseconds: 1)));
      });
    });

    test('reports skipped rows: a line each and one error', () async {
      session.session = user;
      const error = UnknownEnumValueException(ServiceTypeTemplate, 'heat_pump');
      when(() => repository.applyPulled(any())).thenAnswer(
        (_) async => const AppliedRows(
          skipped: [
            SkippedRow(table: 'service_types', id: 's9', error: error),
            SkippedRow(table: 'equipment', id: 'e9', error: error),
            SkippedRow(table: 'profiles', id: 'u1', error: error),
          ],
          equipmentIds: {},
        ),
      );

      await service.sync();

      // The table and the error's type only: no row id, and not the error's
      // text, which quotes the value ('heat_pump').
      expect(verify(() => reporting.log(captureAny())).captured, [
        'sync skipped service_types: UnknownEnumValueException',
        'sync skipped equipment: UnknownEnumValueException',
        'sync skipped profiles: UnknownEnumValueException',
      ]);
      verify(
        () => reporting.recordError(error, any(), reason: 'sync skipped 3 rows'),
      ).called(1);
      expect(service.status.lastError, isNull);
    });

    test('an unexpected local error is reported, keeps the cursor and is retried', () {
      fakeAsync((async) {
        session.session = user;
        when(() => repository.applyPulled(any())).thenThrow(StateError('disk full'));

        unawaited(service.sync());
        async.flushMicrotasks();

        verify(() => reporting.recordError(any(), any(), reason: 'sync')).called(1);
        verify(() => repository.applyPulled(any())).called(1);
        expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
        expect(service.status.isSyncing, isFalse);
        expect(service.status.lastError, SyncFailure.local);

        async.elapse(firstRetry);
        verify(() => repository.applyPulled(any())).called(1);
      });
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

    test("another account's unsent changes: no wipe, no sync, no retry", () {
      fakeAsync((async) {
        syncState.values[SyncStateKey.userId] = 'user-0';
        session.session = user;
        outboxPages([
          [entry(1, 'clients', 'c1')],
        ]);

        unawaited(service.sync());
        async
          ..flushMicrotasks()
          ..elapse(maxRetry * 3);

        verifyNever(() => repository.wipe());
        verifyNever(() => api.push(any()));
        verifyNever(() => api.pull(any()));
        expect(service.status.lastError, SyncFailure.otherAccount);
        expect(syncState.values[SyncStateKey.userId], 'user-0');
        // No retry waits: only the user's choice or another sign-in starts a run.
        expect(async.pendingTimers, isEmpty);
        verify(() => reporting.log(any(that: contains('another account')))).called(1);
      });
    });

    test('no row goes out after the session changed during the run', () async {
      session.session = user;
      final page = Completer<List<OutboxEntry>>();
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((_) => page.future);

      final run = service.sync();
      await pumpEventQueue();
      session.session = const UserSession(userId: 'user-2');
      page.complete([entry(1, 'clients', 'c1')]);
      await run;

      verifyNever(() => api.push(any()));
      verifyNever(() => api.pull(any()));
    });

    test('a push response that arrives after a sign-out is dropped', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      final push = Completer<SyncPushResponse>();
      when(() => api.push(any())).thenAnswer((_) => push.future);

      final run = service.sync();
      await pumpEventQueue();
      session.session = null;
      push.complete(const SyncPushResponse());
      await run;

      verifyNever(() => repository.acknowledge(any()));
      verifyNever(() => repository.applyStale(any()));
      verifyNever(() => api.pull(any()));
    });

    test('a pull response that arrives after a sign-out is dropped', () async {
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

  group('purged', () {
    const purged = {
      'clients': ['c1'],
      'trades': ['t1'],
      'service_types': ['s1'],
    };

    test("is applied in the pull's transaction, after the changes and before the cursor", () async {
      session.session = user;
      when(
        () => api.pull(any()),
      ).thenAnswer((_) async => SyncPullResponse(serverNow: serverNow, purged: purged));
      final calls = <String>[];
      when(() => repository.applyPulled(any())).thenAnswer((_) async {
        calls.add('changes');
        return nothingApplied;
      });
      when(() => catalog.recordPurged(any())).thenAnswer((_) async {
        calls.add('record ${transaction.isRunning}');
      });
      when(() => repository.applyPurged(any())).thenAnswer((_) async {
        calls.add(
          'purged ${transaction.isRunning} '
          'cursor ${syncState.values[SyncStateKey.lastPulledAt]}',
        );
        return const PurgedRows();
      });

      await service.sync();

      expect(calls, ['changes', 'record true', 'purged true cursor null']);
      verify(() => catalog.recordPurged(['t1', 's1'])).called(1);
      verify(() => repository.applyPurged(purged)).called(1);
      expect(syncState.values[SyncStateKey.lastPulledAt], isNotNull);
    });

    test('a failing purge keeps the cursor and shows a local fault', () async {
      session.session = user;
      when(
        () => api.pull(any()),
      ).thenAnswer((_) async => SyncPullResponse(serverNow: serverNow, purged: purged));
      when(() => repository.applyPurged(any())).thenThrow(StateError('disk'));

      await service.sync();

      expect(syncState.values[SyncStateKey.lastPulledAt], isNull);
      expect(service.status.lastError, SyncFailure.local);
    });

    test('nothing purged touches nothing', () async {
      session.session = user;

      await service.sync();

      verifyNever(() => repository.applyPurged(any()));
      verifyNever(() => catalog.recordPurged(any()));
      verifyNever(() => devices.applyPurged(any()));
    });

    test('a service type still in use is recreated, then deleted', () async {
      session.session = user;
      when(
        () => api.pull(any()),
      ).thenAnswer((_) async => SyncPullResponse(serverNow: serverNow, purged: purged));
      final calls = <String>[];
      when(() => repository.applyPurged(any())).thenAnswer((invocation) async {
        final ids = invocation.positionalArguments.single as SyncPurged;
        calls.add('delete ${ids.keys.join(',')}');
        return ids.length > 1 ? const PurgedRows(keptServiceTypes: {'s1'}) : const PurgedRows();
      });
      when(() => catalog.recreateServiceTypes(any())).thenAnswer((_) async {
        calls.add('recreate ${transaction.isRunning}');
      });

      await service.sync();

      expect(calls, [
        'delete clients,trades,service_types',
        'recreate true',
        'delete service_types',
      ]);
      verify(() => catalog.recreateServiceTypes({'s1'})).called(1);
      verify(
        () => repository.applyPurged({
          'service_types': ['s1'],
        }),
      ).called(1);
    });

    test('recomputes the due dates of the equipment of purged visits', () async {
      session.session = user;
      when(() => api.pull(any())).thenAnswer(
        (_) async => SyncPullResponse(
          serverNow: serverNow,
          purged: const {
            'visits': ['v1'],
          },
        ),
      );
      when(
        () => repository.applyPurged(any()),
      ).thenAnswer((_) async => const PurgedRows(equipmentIds: {'e1'}));
      // The purged visit was the last one: the cache goes back to the one before.
      when(() => equipment.find('e1')).thenAnswer(
        (_) async => Equipment(
          id: 'e1',
          clientId: 'c1',
          serviceTypeId: 's1',
          lastVisitAt: DateTime.utc(2026, 11, 2),
          nextDueAt: DateTime.utc(2027, 11, 2),
          createdAt: now,
          updatedAt: now.subtract(const Duration(days: 1)),
        ),
      );
      when(() => serviceTypes.find('s1')).thenAnswer(
        (_) async => ServiceType(
          id: 's1',
          name: 'Przegląd',
          cycleMonths: 12,
          createdAt: now,
          updatedAt: now,
        ),
      );
      when(() => visits.lastDoneAt('e1')).thenAnswer((_) async => DateTime.utc(2025, 11, 2));
      when(() => equipment.upsert(any())).thenAnswer((_) async {});

      await service.sync();

      final saved = verify(() => equipment.upsert(captureAny())).captured.single as Equipment;
      expect(
        (saved.lastVisitAt, saved.nextDueAt),
        (DateTime.utc(2025, 11, 2), DateTime.utc(2026, 11, 2)),
      );
    });

    test('is applied from a push, after the acknowledgement and the stale rows, '
        'in their transaction', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'service_types', 's1'), entry(2, 'equipment', 'e1')],
      ]);
      when(() => api.push(any())).thenAnswer(
        (_) async => const SyncPushResponse(
          rejected: {
            'equipment': [RejectedRow(id: 'e1', code: '23503', message: 'foreign key')],
          },
          purged: {
            'service_types': ['s1'],
          },
        ),
      );
      final calls = <String>[];
      when(() => repository.acknowledge(any())).thenAnswer((_) async => calls.add('ack'));
      when(() => repository.applyStale(any())).thenAnswer((_) async {
        calls.add('stale');
        return nothingApplied;
      });
      // The first pass keeps s1 (new equipment on it was rejected); the second deletes it.
      var firstPass = true;
      when(() => repository.applyPurged(any())).thenAnswer((_) async {
        calls.add('purged ${transaction.isRunning}');
        final kept = firstPass ? const {'s1'} : const <String>{};
        firstPass = false;
        return PurgedRows(keptServiceTypes: kept);
      });
      when(() => catalog.recreateServiceTypes(any())).thenAnswer((_) async {
        calls.add('recreate ${transaction.isRunning}');
      });

      await service.sync();

      expect(calls, ['ack', 'stale', 'purged true', 'recreate true', 'purged true']);
      verify(() => repository.acknowledge([1])).called(1);
      verify(() => catalog.recordPurged(['s1'])).called(1);
      verify(() => catalog.recreateServiceTypes({'s1'})).called(1);
    });

    test(
      'a push answered with purged ids stops paging and runs once more from the start',
      () async {
        service = build(batchSize: 1);
        session.session = user;
        outboxPages([
          [entry(1, 'clients', 'c1')],
          [entry(2, 'visits', 'v1')],
        ]);
        var pushes = 0;
        when(() => api.push(any())).thenAnswer(
          (_) async => SyncPushResponse(
            purged: {
              if (pushes++ == 0) 'clients': ['c1'],
            },
          ),
        );

        await service.sync();

        verify(() => api.push(any())).called(2);
        verify(
          () => repository.pending(
            limit: 1,
            after: any(named: 'after', that: isNull),
          ),
        ).called(2);
        verify(() => api.pull(any())).called(2);
      },
    );

    test('tells DevicesService after the commit, from a push and from a pull', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'devices', 'd1')],
      ]);
      when(() => api.push(any())).thenAnswer(
        (_) async => const SyncPushResponse(
          purged: {
            'devices': ['d1'],
          },
        ),
      );
      var pulls = 0;
      when(() => api.pull(any())).thenAnswer(
        (_) async => SyncPullResponse(
          serverNow: serverNow,
          purged: {
            if (pulls++ == 0) 'devices': ['d2'],
          },
        ),
      );
      final inTransaction = <bool>[];
      when(() => devices.applyPurged(any())).thenAnswer((_) async {
        inTransaction.add(transaction.isRunning);
      });

      await service.sync();

      verify(() => devices.applyPurged(['d1'])).called(1);
      verify(() => devices.applyPurged(['d2'])).called(1);
      expect(inTransaction, [false, false]);
    });
  });

  group('restore', () {
    test('init reads which account the phone holds, before the first screen', () async {
      syncState.values[SyncStateKey.userId] = 'user-1';
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';
      when(() => api.pull(any())).thenAnswer((_) => Completer<SyncPullResponse>().future);

      await service.init();

      expect(service.status.restoredUserId, 'user-1');
      expect(service.isRestored, isFalse, reason: 'no session');
      session.session = user;
      expect(service.isRestored, isTrue);
      session.session = const UserSession(userId: 'user-2');
      expect(service.isRestored, isFalse);
    });

    test('a purged device of a pull reaches the devices when isUntouched throws', () async {
      session.session = user;
      when(catalog.isUntouched).thenThrow(StateError('disk'));
      when(() => api.pull(any())).thenAnswer(
        (_) async => SyncPullResponse(
          serverNow: serverNow,
          purged: const {
            'devices': ['d1'],
          },
        ),
      );

      await service.sync();

      verify(() => devices.applyPurged(['d1'])).called(1);
      expect(service.status.lastError, SyncFailure.local);
    });

    test('an owner without a completed pull is not restored', () async {
      syncState.values[SyncStateKey.userId] = 'user-1';
      session.session = user;
      when(catalog.isUntouched).thenAnswer((_) async => true);
      when(() => api.pull(any())).thenAnswer((_) => Completer<SyncPullResponse>().future);

      await service.init();

      expect(service.isRestored, isFalse);
      expect(service.status.needsOnboarding, isFalse);
    });

    test('init counts the account as not restored when isUntouched throws', () async {
      syncState.values[SyncStateKey.userId] = 'user-1';
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';
      when(catalog.isUntouched).thenThrow(StateError('disk'));

      await service.init();
      session.session = user;

      expect(service.status.restoredUserId, isNull);
      expect(service.isRestored, isFalse);
      verify(() => reporting.recordError(any(), any(), reason: 'sync init')).called(1);
    });

    test('a failed read counts as not restored and the app still starts', () async {
      final failing = MockSyncStateRepository();
      when(() => failing.read(any())).thenThrow(StateError('disk'));
      final broken = SyncServiceImpl(
        api,
        repository,
        failing,
        transaction,
        visits,
        equipment,
        serviceTypes,
        catalog,
        devices,
        session,
        status,
        reporting,
        online: online.stream,
      );
      addTearDown(broken.dispose);
      session.session = user;

      await broken.init();

      expect(broken.isRestored, isFalse);
      verify(() => reporting.recordError(any(), any(), reason: 'sync init')).called(1);
    });

    test('the first pull restores, even when the push of the run failed', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      when(() => api.push(any())).thenThrow(const SyncFailedException(SyncFailure.server));
      final seen = <bool>[];
      final subscription = service.watchStatus().listen((_) => seen.add(service.isRestored));
      addTearDown(subscription.cancel);

      await service.sync();
      await pumpEventQueue();

      expect(service.isRestored, isTrue);
      expect(service.status.lastError, SyncFailure.server);
      expect(seen.last, isTrue, reason: 'the gate hears of it');
      verifyNever(() => repository.wipe());
    });

    test('a phone with no owner keeps its rows and pushes them', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);

      await service.sync();

      verifyNever(() => repository.wipe());
      verify(() => api.push(any())).called(1);
      expect(syncState.values[SyncStateKey.userId], 'user-1');
    });

    test('another account with nothing unsent is wiped at once, then restored', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-02T10:00:00.000Z';
      await service.init();
      expect(service.status.restoredUserId, 'user-0');

      session.session = user;
      await service.sync();

      verify(() => repository.wipe()).called(1);
      expect(wipedInTransaction, isTrue);
      expect(syncState.inTransaction[SyncStateKey.userId], isTrue);
      expect(syncState.values[SyncStateKey.userId], 'user-1');
      verify(() => api.pull(null)).called(1);
      expect(service.isRestored, isTrue);
    });

    test('a failed first pull leaves the phone unrestored', () async {
      session.session = user;
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));

      await service.sync();

      expect(service.isRestored, isFalse);
      expect(service.status.lastError, SyncFailure.offline);
    });

    test('a wipe forgets the previous account before the pull lands', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-02T10:00:00.000Z';
      when(catalog.isUntouched).thenAnswer((_) async => true);
      await service.init();
      expect(service.status.needsOnboarding, isTrue);
      final pull = Completer<SyncPullResponse>();
      when(() => api.pull(any())).thenAnswer((_) => pull.future);

      session.session = user;
      await pumpEventQueue();
      expect(service.status.restoredUserId, isNull);
      expect(service.status.needsOnboarding, isFalse);
      // "Wyloguj" mid-pull, then the previous account again: its data is gone.
      session.session = const UserSession(userId: 'user-0');
      expect(service.isRestored, isFalse);

      // user-1's pull is dropped; user-0 is wiped in and restored from the
      // server like any other account.
      pull.complete(SyncPullResponse(serverNow: serverNow));
      await pumpEventQueue();
      verify(() => repository.wipe()).called(2);
      verify(() => api.pull(null)).called(2);
      expect(service.isRestored, isTrue);
    });

    test('wipeOtherAccount discards the unsent changes, then restores', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      await service.sync();
      expect(service.status.lastError, SyncFailure.otherAccount);

      await service.wipeOtherAccount();

      verify(() => repository.wipe()).called(1);
      verifyNever(() => api.push(any()));
      verify(() => api.pull(null)).called(1);
      expect(service.isRestored, isTrue);
      expect(service.status.lastError, isNull);
    });

    test('a failed wipe changes nothing; a sign-out drops the agreement', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((_) async => [entry(1, 'clients', 'c1')]);
      when(() => repository.wipe()).thenThrow(StateError('disk'));
      await service.init();
      session.session = user;
      await pumpEventQueue();
      expect(service.status.lastError, SyncFailure.otherAccount);

      await service.wipeOtherAccount();

      verify(() => repository.wipe()).called(1);
      expect(syncState.values[SyncStateKey.userId], 'user-0');
      expect(service.isRestored, isFalse);
      expect(service.status.lastError, SyncFailure.local, reason: 'the screen says so');
      verifyNever(() => api.pull(any()));

      session.session = null;
      await pumpEventQueue();
      session.session = user;
      await pumpEventQueue();

      verifyNever(() => repository.wipe());
      expect(service.status.lastError, SyncFailure.otherAccount);
    });

    test('a retry after a failed wipe still wipes: the agreement holds', () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      session.session = user;
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((_) async => [entry(1, 'clients', 'c1')]);
      when(() => repository.wipe()).thenThrow(StateError('disk'));
      await service.wipeOtherAccount();
      expect(service.status.lastError, SyncFailure.local);

      when(() => repository.wipe()).thenAnswer((_) async {
        syncState.values.clear();
        outboxPages([]);
      });
      await service.sync();

      verify(() => repository.wipe()).called(2);
      expect(service.isRestored, isTrue);
      expect(service.status.lastError, isNull);
    });

    test("one account's agreement never wipes for another", () async {
      syncState.values[SyncStateKey.userId] = 'user-0';
      session.session = user;
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((_) async => [entry(1, 'clients', 'c1')]);
      when(() => repository.wipe()).thenThrow(StateError('disk'));

      await service.wipeOtherAccount();
      session.session = const UserSession(userId: 'user-2');
      await service.sync();

      verify(() => repository.wipe()).called(1);
      expect(service.status.lastError, SyncFailure.otherAccount);
    });

    test('a session change clears the previous failure', () async {
      when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));
      await service.init();
      session.session = user;
      await pumpEventQueue();
      expect(service.status.lastError, SyncFailure.offline);

      session.session = null;
      await pumpEventQueue();

      expect(service.status.lastError, isNull);
    });
  });

  group('triggers', () {
    test('a session at start or a sign-in runs a sync', () {
      fakeAsync((async) {
        unawaited(service.init());
        async.flushMicrotasks();
        verifyNever(() => api.pull(any()));

        session.session = user;
        async.flushMicrotasks();

        verify(() => api.pull(any())).called(1);
      });
    });

    test('the connection returning runs a sync; staying online does not', () {
      fakeAsync((async) {
        session.session = user;
        unawaited(service.init());
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);

        online.add(true);
        async.flushMicrotasks();
        verifyNever(() => api.pull(any()));

        online
          ..add(false)
          ..add(true);
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);
      });
    });

    test('a failed connection check is reported and keeps the last state', () async {
      await service.init();
      online.add(false);
      await pumpEventQueue();

      online.addError(StateError('check failed'));
      await pumpEventQueue();

      expect(service.status.isOnline, isFalse);
      verify(
        () => reporting.recordError(any(that: isA<StateError>()), any(), reason: 'connectivity'),
      ).called(1);
    });

    test('the status is online until the phone reports otherwise, then follows it', () async {
      await service.init();
      final seen = <bool>[];
      final subscription = service.watchStatus().listen((s) => seen.add(s.isOnline));
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      online
        ..add(false)
        ..add(false)
        ..add(true);
      await pumpEventQueue();

      expect(seen, [true, false, true]);
    });

    test('a run and the outbox keep the status offline', () async {
      session.session = user;
      await service.init();
      online.add(false);
      outbox.add((count: 1, lastId: 1, hasRefused: false));
      await pumpEventQueue();

      await service.sync();

      expect(
        service.status,
        const SyncStatus(pendingCount: 1, isOnline: false, restoredUserId: 'user-1'),
      );
    });

    test('S453: a refusal in the outbox is in the status until it goes', () async {
      session.session = user;
      await service.init();

      outbox.add((count: 1, lastId: 1, hasRefused: true));
      await pumpEventQueue();
      expect(service.status.hasRefusedChanges, isTrue);

      outbox.add((count: 0, lastId: null, hasRefused: false));
      await pumpEventQueue();
      expect(service.status.hasRefusedChanges, isFalse);
    });

    test('a local write runs a sync after the debounce; a count change alone does not', () {
      fakeAsync((async) {
        session.session = user;
        unawaited(service.init());
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);

        outbox.add((count: 2, lastId: 7, hasRefused: false)); // the first value is the baseline
        async.elapse(debounce * 2);
        verifyNever(() => api.pull(any()));
        expect(service.status.pendingCount, 2);

        outbox.add((
          count: 1,
          lastId: 7,
          hasRefused: false,
        )); // an acknowledgement or a failure record
        async.elapse(debounce * 2);
        verifyNever(() => api.pull(any()));

        outbox
          ..add((count: 1, lastId: 8, hasRefused: false)) // a write replacing the pending entry
          ..add((count: 2, lastId: 9, hasRefused: false));
        async.elapse(debounce - const Duration(milliseconds: 1));
        verifyNever(() => api.pull(any()));
        async.elapse(const Duration(milliseconds: 1));
        verify(() => api.pull(any())).called(1);
      });
    });

    test('a new session starts its retries from the first delay', () {
      fakeAsync((async) {
        when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));
        unawaited(service.init());
        session.session = user;
        // Four failed runs: the next retry would wait 4 × 5 s → the 20 s cap.
        async
          ..flushMicrotasks()
          ..elapse(firstRetry * 7);
        verify(() => api.pull(any())).called(4);

        session.session = null;
        async.flushMicrotasks();
        session.session = user;
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);

        async.elapse(firstRetry - const Duration(milliseconds: 1));
        verifyNever(() => api.pull(any()));
        async.elapse(const Duration(milliseconds: 1));
        verify(() => api.pull(any())).called(1);
      });
    });

    test("a failure of the previous session's run is not the new session's", () {
      fakeAsync((async) {
        final firstPull = Completer<SyncPullResponse>();
        var pulls = 0;
        when(() => api.pull(any())).thenAnswer((_) {
          pulls++;
          return pulls == 1
              ? firstPull.future
              : Future.error(const SyncFailedException(SyncFailure.offline));
        });
        final errors = <SyncFailure?>[];
        final subscription = service.watchStatus().listen((s) => errors.add(s.lastError));
        session.session = user;
        unawaited(service.init());
        async.flushMicrotasks();

        // user-1's pull is still out when user-2 signs in; it then fails.
        session.session = const UserSession(userId: 'user-2');
        async.flushMicrotasks();
        firstPull.completeError(const SyncFailedException(SyncFailure.server));
        async.flushMicrotasks();

        // user-2's own run failed offline: its retry is the first one, 5 s.
        expect(pulls, 2);
        expect(errors, isNot(contains(SyncFailure.server)));
        expect(service.status.lastError, SyncFailure.offline);
        async.elapse(firstRetry - const Duration(milliseconds: 1));
        expect(pulls, 2);
        async.elapse(const Duration(milliseconds: 1));
        expect(pulls, 3);
        unawaited(subscription.cancel());
      });
    });

    test('a sign-out stops the triggers and the pending retry', () {
      fakeAsync((async) {
        when(() => api.pull(any())).thenThrow(const SyncFailedException(SyncFailure.offline));
        session.session = user;
        unawaited(service.init());
        outbox.add((count: 0, lastId: null, hasRefused: false));
        async.flushMicrotasks();
        verify(() => api.pull(any())).called(1);

        session.session = null;
        async.flushMicrotasks();
        online
          ..add(false)
          ..add(true);
        outbox.add((count: 1, lastId: 1, hasRefused: false));
        async.elapse(maxRetry * 3);

        verifyNever(() => api.push(any()));
        verifyNever(() => api.pull(any()));
      });
    });

    test('watchStatus follows the outbox count', () async {
      await service.init();
      final seen = <int>[];
      final subscription = service.watchStatus().listen((s) => seen.add(s.pendingCount));
      addTearDown(subscription.cancel);
      await pumpEventQueue();

      outbox.add((count: 3, lastId: 3, hasRefused: false));
      await pumpEventQueue();

      expect(seen, [0, 3]);
    });
  });

  group('a deletion was sent', () {
    const other = UserSession(userId: 'user-2');
    String? marker() => syncState.values[SyncStateKey.deletionSentFor];

    /// The phone holds [user]'s restored data and a deletion of it was sent.
    void deletedPhone() => syncState.values.addAll({
      SyncStateKey.userId: user.userId,
      SyncStateKey.lastPulledAt: '2026-12-02T10:00:00.000Z',
      SyncStateKey.deletionSentFor: user.userId,
    });

    /// Fails the first [failures] wipes; [calls] counts every try.
    var calls = 0;
    void failWipes(int failures) {
      calls = 0;
      when(() => repository.wipe()).thenAnswer((_) async {
        if (calls++ < failures) throw StateError('database is locked');
        syncState.values.clear();
      });
    }

    test('S298: sendDeletion stores the marker in a transaction before send', () async {
      session.session = user;
      String? seen;

      await service.sendDeletion(() async => seen = marker());

      expect(seen, 'user-1');
      expect(syncState.inTransaction[SyncStateKey.deletionSentFor], isTrue);
      expect(marker(), 'user-1');
    });

    test('S298: sendDeletion waits for the run in progress', () async {
      session.session = user;
      final pull = Completer<SyncPullResponse>();
      when(() => api.pull(any())).thenAnswer((_) => pull.future);
      final run = service.sync();
      await pumpEventQueue();
      var sent = false;

      final deletion = service.sendDeletion(() async => sent = true);
      await pumpEventQueue();
      expect(sent, isFalse);
      expect(marker(), isNull);
      pull.complete(SyncPullResponse(serverNow: serverNow));
      await Future.wait([run, deletion]);

      expect(sent, isTrue);
    });

    test('S298: a sync() during the request starts after it, even behind a run', () async {
      session.session = user;
      final pull = Completer<SyncPullResponse>();
      var pulls = 0;
      when(() => api.pull(any())).thenAnswer(
        (_) => pulls++ == 0 ? pull.future : Future.value(SyncPullResponse(serverNow: serverNow)),
      );
      final first = service.sync();
      await pumpEventQueue();
      // Asked for before the deletion, so it goes first.
      final second = service.sync();
      final request = Completer<void>();
      final deletion = service.sendDeletion(() => request.future);
      final third = service.sync();

      pull.complete(SyncPullResponse(serverNow: serverNow));
      await Future.wait([first, second]);
      await pumpEventQueue();
      expect(pulls, 2);

      request.complete();
      await Future.wait([deletion, third]);
      expect(pulls, 3);
    });

    test('S298: a purge during a run does not go ahead of a waiting request', () async {
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      final push = Completer<SyncPushResponse>();
      when(() => api.push(any())).thenAnswer((_) => push.future);
      final calls = <String>[];
      when(() => api.pull(any())).thenAnswer((_) async {
        calls.add('pull');
        return SyncPullResponse(serverNow: serverNow);
      });
      final run = service.sync();
      await pumpEventQueue();
      final deletion = service.sendDeletion(() async => calls.add('send'));

      push.complete(
        const SyncPushResponse(
          purged: {
            'clients': ['c1'],
          },
        ),
      );
      await Future.wait([run, deletion]);

      expect(calls, ['pull', 'send', 'pull']);
    });

    test('S298: a marker that cannot be stored sends nothing', () async {
      session.session = user;
      syncState.failingWrite = SyncStateKey.deletionSentFor;
      var sent = false;

      await expectLater(service.sendDeletion(() async => sent = true), throwsStateError);

      expect(sent, isFalse);
    });

    test('S298: the marker stays after a send that failed', () async {
      session.session = user;
      const failure = AccountFailedException(AccountFailure.offline);

      await expectLater(service.sendDeletion(() async => throw failure), throwsA(failure));

      expect(marker(), 'user-1');
      expect(await service.isDeletionSent(), isTrue);
      // The gate is free again.
      await service.sync();
      verify(() => api.pull(any())).called(1);
    });

    for (final (change, next) in [('a sign-out', null), ('another account', other)]) {
      test('S298: $change before the turn sends nothing', () async {
        session.session = user;
        var sent = false;

        final deletion = service.sendDeletion(() async => sent = true);
        session.session = next;

        await expectLater(
          deletion,
          throwsA(const AccountFailedException(AccountFailure.unauthorized)),
        );
        expect(sent, isFalse);
        expect(marker(), isNull);
      });
    }

    test('without a session nothing is sent', () async {
      await expectLater(
        service.sendDeletion(() async => fail('sent')),
        throwsA(const AccountFailedException(AccountFailure.unauthorized)),
      );
      expect(await service.isDeletionSent(), isFalse);
    });

    test('forgetDeletion removes the marker', () async {
      session.session = user;
      await service.sendDeletion(() async {});

      await service.forgetDeletion();

      expect(marker(), isNull);
      expect(await service.isDeletionSent(), isFalse);
    });

    test('S300: the session ends without a marker: nothing is wiped', () async {
      deletedPhone();
      syncState.values.remove(SyncStateKey.deletionSentFor);
      session.session = user;
      await service.init();
      await pumpEventQueue();

      session.session = null;
      await pumpEventQueue();
      await service.wipeDeletedAccount();

      verifyNever(() => repository.wipe());
      expect(service.status.restoredUserId, 'user-1');
    });

    test('S301: init with the marker and no session wipes', () async {
      deletedPhone();
      when(catalog.isUntouched).thenAnswer((_) async => true);

      await service.init();
      await pumpEventQueue();

      verify(() => repository.wipe()).called(1);
      expect(wipedInTransaction, isTrue);
      expect(service.status.restoredUserId, isNull);
      expect(service.status.needsOnboarding, isFalse);
    });

    test('S301: init with the marker and its session does not wipe or remove it', () async {
      deletedPhone();
      session.session = user;

      await service.init();
      await pumpEventQueue();

      verifyNever(() => repository.wipe());
      expect(marker(), 'user-1');
    });

    test("S301: a marker never wipes another account's data", () async {
      deletedPhone();
      syncState.values[SyncStateKey.userId] = 'user-2';

      await service.init();
      await pumpEventQueue();

      verifyNever(() => repository.wipe());
      expect(marker(), 'user-1');
    });

    test('S303: a push with one stored row removes the marker; a later sign-out keeps '
        'the data', () async {
      deletedPhone();
      session.session = user;
      outboxPages([
        [entry(1, 'clients', 'c1'), entry(2, 'clients', 'c2')],
      ]);
      when(() => api.push(any())).thenAnswer(
        (_) async => const SyncPushResponse(
          rejected: {
            'clients': [RejectedRow(id: 'c2', code: '23514', message: 'check violation')],
          },
        ),
      );
      await service.init();
      await pumpEventQueue();
      expect(marker(), isNull);

      session.session = null;
      await pumpEventQueue();

      verifyNever(() => repository.wipe());
    });

    test('S303: a push of rejected, stale and purged rows only, and an empty pull, keep '
        'the marker', () async {
      deletedPhone();
      session.session = user;
      outboxPages([
        [entry(1, 'profiles', 'user-1'), entry(2, 'clients', 'c1'), entry(3, 'visits', 'v1')],
      ]);
      when(() => api.push(any())).thenAnswer(
        (_) async => const SyncPushResponse(
          stale: {
            'profiles': [
              {'user_id': 'user-1'},
            ],
          },
          rejected: {
            'clients': [RejectedRow(id: 'c1', code: '23503', message: 'foreign key')],
          },
          purged: {
            'visits': ['v1'],
          },
        ),
      );
      await service.init();
      await pumpEventQueue();
      verify(() => api.pull(any())).called(greaterThan(0));
      expect(marker(), 'user-1');

      session.session = null;
      await pumpEventQueue();

      verify(() => repository.wipe()).called(1);
    });

    test('S304: two failed wipes and a good one: wiped, nothing reported', () {
      fakeAsync((async) {
        deletedPhone();
        failWipes(2);

        unawaited(service.init());
        async.flushMicrotasks();
        expect(calls, 1);
        async.elapse(const Duration(milliseconds: 999));
        expect(calls, 1);
        async.elapse(const Duration(milliseconds: 1));
        expect(calls, 2);
        async.elapse(const Duration(seconds: 1));

        expect(calls, 3);
        expect(syncState.values, isEmpty);
        expect(service.status.restoredUserId, isNull);
        verifyNever(() => reporting.recordError(any(), any(), reason: any(named: 'reason')));
      });
    });

    test('S304: three failures: one report without the account id, the marker stays and '
        'the next init wipes', () async {
      service = build(wipeRetry: Duration.zero);
      deletedPhone();
      failWipes(3);

      await service.init();
      await pumpEventQueue();

      expect(calls, 3);
      expect(marker(), 'user-1');
      expect(service.status.restoredUserId, 'user-1');
      final report = verify(
        () => reporting.recordError(captureAny(), any(), reason: captureAny(named: 'reason')),
      )..called(1);
      expect('${report.captured}', isNot(contains('user-1')));
      verifyNever(() => reporting.log(any()));

      final next = build();
      addTearDown(next.dispose);
      await next.init();
      await pumpEventQueue();

      expect(calls, 4);
      expect(syncState.values, isEmpty);
    });

    test('dispose does not wait out the pause before the next try', () async {
      service = build(wipeRetry: const Duration(hours: 1));
      deletedPhone();
      failWipes(1);
      await service.init();
      await pumpEventQueue();

      await service.dispose();

      expect(calls, 1);
    });

    /// Init without a session, on a phone where all three wipes failed.
    Future<void> failedWipe() async {
      service = build(wipeRetry: Duration.zero);
      deletedPhone();
      failWipes(3);
      await service.init();
      await pumpEventQueue();
      expect(calls, 3);
    }

    test('S305: after a failed wipe, a sign-in to the same account removes the marker and '
        'keeps the data', () async {
      await failedWipe();

      session.session = user;
      await pumpEventQueue();
      expect(marker(), isNull);
      session.session = null;
      await pumpEventQueue();

      expect(calls, 3);
      expect(syncState.values[SyncStateKey.userId], 'user-1');
    });

    test('S305: after a failed wipe, a sign-in to another account wipes without asking '
        'about unsent changes', () async {
      await failedWipe();
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((invocation) async {
        // Unsent until the wipe.
        return calls > 3 ? [] : [entry(1, 'clients', 'c1')];
      });

      session.session = other;
      await pumpEventQueue();

      expect(calls, 4);
      expect(service.status.lastError, isNull);
      expect(syncState.values[SyncStateKey.userId], 'user-2');
      expect(marker(), isNull);
    });

    test('another account taking over with no sign-out wipes once, without asking, even '
        'behind a queued run', () async {
      deletedPhone();
      session.session = user;
      final pull = Completer<SyncPullResponse>();
      var pulls = 0;
      when(() => api.pull(any())).thenAnswer(
        (_) => pulls++ == 0 ? pull.future : Future.value(SyncPullResponse(serverNow: serverNow)),
      );
      await service.init();
      await pumpEventQueue();
      when(
        () => repository.pending(
          limit: any(named: 'limit'),
          after: any(named: 'after'),
        ),
      ).thenAnswer((_) async => wipedInTransaction == null ? [entry(1, 'clients', 'c1')] : []);
      // Asked for by the first account, runs once the second is signed in.
      final queued = service.sync();

      session.session = other;
      pull.complete(SyncPullResponse(serverNow: serverNow));
      await queued;
      await pumpEventQueue();

      verify(() => repository.wipe()).called(1);
      expect(syncState.values[SyncStateKey.userId], 'user-2');
      expect(marker(), isNull);
      expect(service.status.lastError, isNull);
    });

    test('dispose leaves a queued wipe and a queued request undone', () async {
      deletedPhone();
      session.session = user;
      final pull = Completer<SyncPullResponse>();
      when(() => api.pull(any())).thenAnswer((_) => pull.future);
      await service.init();
      await pumpEventQueue();
      syncState.values.remove(SyncStateKey.deletionSentFor);
      final request = expectLater(
        service.sendDeletion(() async => fail('sent')),
        throwsA(const AccountFailedException(AccountFailure.unauthorized)),
      );
      final wipe = service.wipeDeletedAccount();

      final disposed = service.dispose();
      pull.complete(SyncPullResponse(serverNow: serverNow));
      await Future.wait([disposed, request, wipe]);

      expect(marker(), isNull);
      verifyNever(() => repository.wipe());
    });

    test('a marker without an owner does not outlive a sign-in to another account', () async {
      syncState.values[SyncStateKey.deletionSentFor] = 'user-1';
      session.session = other;

      await service.sync();

      verify(() => repository.wipe()).called(1);
      expect(syncState.values[SyncStateKey.userId], 'user-2');
      expect(marker(), isNull);
    });

    test('a sign-in ended before its run got a turn still removes the marker', () async {
      await failedWipe();

      session
        ..session = user
        ..session = null;
      await pumpEventQueue();

      expect(marker(), isNull);
      expect(calls, 3);
    });

    test('a removal that failed after a sign-in is tried again before any wipe', () async {
      await failedWipe();
      syncState.failingWrite = SyncStateKey.deletionSentFor;

      session.session = user;
      await pumpEventQueue();
      expect(service.status.lastError, SyncFailure.local);
      expect(await service.isDeletionSent(), isFalse);
      verifyNever(() => api.pull(any()));

      syncState.failingWrite = null;
      session.session = null;
      await pumpEventQueue();

      expect(marker(), isNull);
      expect(calls, 3);
    });

    test('a sign-in while the wipe runs ends it quietly: no second try, no report', () async {
      service = build(wipeRetry: const Duration(hours: 1));
      deletedPhone();
      when(() => repository.wipe()).thenAnswer((_) async => session.session = user);

      await service.init();
      await pumpEventQueue();

      verify(() => repository.wipe()).called(1);
      // The turn has ended, so the sign-in's run went through.
      verify(() => api.pull(any())).called(1);
      verifyNever(() => reporting.recordError(any(), any(), reason: any(named: 'reason')));
    });

    test('a direct wipe call keeps the data of the signed-in account', () async {
      deletedPhone();
      session.session = user;
      await service.init();
      await pumpEventQueue();

      await service.wipeDeletedAccount();

      verifyNever(() => repository.wipe());
      expect(marker(), 'user-1');
    });

    test("another account's marker does not discard the owner's unsent changes", () async {
      syncState.values.addAll({
        SyncStateKey.userId: 'user-1',
        SyncStateKey.deletionSentFor: 'user-2',
      });
      outboxPages([
        [entry(1, 'clients', 'c1')],
      ]);
      session.session = const UserSession(userId: 'user-3');

      await service.sync();

      expect(service.status.lastError, SyncFailure.otherAccount);
      verifyNever(() => repository.wipe());
    });

    /// A deletion whose request is out while its account signs out and in again.
    Future<(Future<void>, Completer<void>)> signInDuringSend() async {
      session.session = user;
      await service.init();
      await pumpEventQueue();
      final request = Completer<void>();
      final deletion = service.sendDeletion(() => request.future);
      await pumpEventQueue();
      session
        ..session = null
        ..session = user;
      await pumpEventQueue();
      return (deletion, request);
    }

    test('a sign-in during a request that succeeds keeps the marker', () async {
      final (deletion, request) = await signInDuringSend();

      request.complete();
      await deletion;
      await service.sync();

      expect(marker(), 'user-1');
      expect(await service.isDeletionSent(), isTrue);
    });

    test('a sign-in during a request that fails removes the marker', () async {
      final (deletion, request) = await signInDuringSend();
      const failure = AccountFailedException(AccountFailure.offline);
      final thrown = expectLater(deletion, throwsA(failure));

      request.completeError(failure);
      await thrown;
      await service.sync();

      expect(marker(), isNull);
    });

    test('a deletion sent after a sign-in keeps its marker', () async {
      await service.init();
      syncState.failingWrite = SyncStateKey.deletionSentFor;
      syncState.values[SyncStateKey.deletionSentFor] = 'user-1';
      session.session = user;
      await pumpEventQueue();
      syncState.failingWrite = null;

      await service.sendDeletion(() async {});
      await service.sync();

      expect(marker(), 'user-1');
    });
  });

  test('dispose waits for the run and stops every trigger', () async {
    final pull = Completer<SyncPullResponse>();
    session.session = user;
    when(() => api.pull(any())).thenAnswer((_) => pull.future);
    await service.init();
    await pumpEventQueue();
    verify(() => api.pull(any())).called(1);

    var disposed = false;
    unawaited(service.dispose().then((_) => disposed = true));
    await pumpEventQueue();
    expect(disposed, isFalse);
    pull.complete(SyncPullResponse(serverNow: serverNow));
    await pumpEventQueue();
    expect(disposed, isTrue);
    // The response that arrived during dispose stored nothing.
    verifyNever(() => repository.applyPulled(any()));
    expect(syncState.values[SyncStateKey.lastPulledAt], isNull);

    session.session = const UserSession(userId: 'user-2');
    online
      ..add(false)
      ..add(true);
    outbox.add((count: 1, lastId: 1, hasRefused: false));
    await pumpEventQueue();
    await service.sync();

    verifyNever(() => api.pull(any()));
  });
}
