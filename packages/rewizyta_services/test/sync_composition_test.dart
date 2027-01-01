import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';
import 'package:uuid/uuid.dart';

import 'helpers/mocks.dart';

class MockEquipmentService() extends Mock implements EquipmentService;

class MockVisitsService() extends Mock implements VisitsService;

class MockRemindersService() extends Mock implements RemindersService;

/// The server, answering from what the test sets; records every push.
final class FakeSyncApi() implements SyncApi {
  final pushed = <SyncChanges>[];
  SyncPushResponse pushResponse = const SyncPushResponse();
  SyncPullResponse pullResponse = SyncPullResponse(serverNow: DateTime.utc(2026, 12, 4, 10));

  /// Run while the call is out, before its answer.
  Future<void> Function()? onPush;
  Future<void> Function()? onPull;

  @override
  Future<SyncPushResponse> push(SyncChanges changes) async {
    pushed.add(changes);
    await onPush?.call();
    return pushResponse;
  }

  @override
  Future<SyncPullResponse> pull(DateTime? since) async {
    await onPull?.call();
    return pullResponse;
  }
}

/// The real repository; [onFindByTemplate] runs after each template lookup.
final class HookedServiceTypes(final ServiceTypesRepository _inner)
    implements ServiceTypesRepository {
  void Function(ServiceTypeTemplate template)? onFindByTemplate;

  @override
  Stream<List<ServiceType>> watchAll() => _inner.watchAll();

  @override
  Future<ServiceType?> find(String id) => _inner.find(id);

  @override
  Future<ServiceType?> findByTemplate(ServiceTypeTemplate template) async {
    final found = await _inner.findByTemplate(template);
    onFindByTemplate?.call(template);
    return found;
  }

  @override
  Future<void> upsert(ServiceType serviceType) => _inner.upsert(serviceType);
}

/// The real repository; [onWipe] runs after each wipe, in its transaction.
final class HookedSyncRepository(final SyncRepository _inner) implements SyncRepository {
  Future<void> Function()? onWipe;
  int wipes = 0;

  @override
  Future<List<OutboxEntry>> pending({required int limit, OutboxEntry? after}) =>
      _inner.pending(limit: limit, after: after);

  @override
  Future<void> acknowledge(Iterable<int> ids) => _inner.acknowledge(ids);

  @override
  Future<void> recordFailures(Map<int, String> errors) => _inner.recordFailures(errors);

  @override
  Stream<({int count, int? lastId, bool hasRefused})> watchOutbox() => _inner.watchOutbox();

  @override
  Future<AppliedRows> applyPulled(SyncChanges changes) => _inner.applyPulled(changes);

  @override
  Future<AppliedRows> applyStale(SyncChanges changes) => _inner.applyStale(changes);

  @override
  Future<PurgedRows> applyPurged(SyncPurged purged) => _inner.applyPurged(purged);

  @override
  Future<void> wipe() async {
    wipes++;
    await _inner.wipe();
    await onWipe?.call();
  }
}

/// The real runner; [onRun] runs before each transaction is asked for,
/// [onCommit] after each commit.
final class HookedTransaction(final TransactionRunner _inner) implements TransactionRunner {
  void Function()? onRun;
  void Function()? onCommit;

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    onRun?.call();
    final result = await _inner.run(action);
    onCommit?.call();
    return result;
  }
}

/// `SyncServiceImpl` with the real repositories, transaction runner, catalogue
/// and devices service on an in-memory database: what the fakes in
/// sync_service_impl_test.dart cannot show, that a failure inside a run's
/// transaction rolls all of it back.
void main() {
  const userA = UserSession(userId: 'a3c2f1d4-5b6e-4f70-8a91-b2c3d4e5f607');
  const userB = UserSession(userId: 'b4d3e2c1-6a5f-4e81-9b02-c3d4e5f6a718');
  const typeId = '6f1d2c3b-4a59-4e8f-9d7c-6b5a4f3e2d1c';
  const cursor = '2026-12-01T10:00:00.000Z';
  final t0 = DateTime.utc(2026, 11);
  late AppDatabase db;
  late SyncStateRepositoryImpl syncState;
  late HookedServiceTypes serviceTypes;
  late HookedSyncRepository syncRepository;
  late HookedTransaction syncTransaction;
  late HookedTransaction catalogTransaction;
  late EquipmentRepositoryImpl equipment;
  late FakeSyncApi api;
  late FakePushNotificationsService push;
  late UserSessionObserverImpl session;
  late SyncStatusObserverImpl status;
  late CatalogServiceImpl catalog;
  late DevicesServiceImpl devices;
  late SyncServiceImpl sync;
  late StreamController<bool> online;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    syncState = SyncStateRepositoryImpl(db);
    serviceTypes = HookedServiceTypes(ServiceTypesRepositoryImpl(db));
    equipment = EquipmentRepositoryImpl(db);
    final transaction = TransactionRunnerImpl(db);
    syncTransaction = HookedTransaction(transaction);
    catalogTransaction = HookedTransaction(transaction);
    final visits = VisitsRepositoryImpl(db);
    api = FakeSyncApi();
    push = FakePushNotificationsService()..token = 'test-token-1';
    session = UserSessionObserverImpl();
    status = SyncStatusObserverImpl();
    const reporting = NoopReportingService();
    devices = DevicesServiceImpl(
      push,
      DevicesRepositoryImpl(db),
      syncState,
      transaction,
      session,
      status,
      reporting,
      platform: DevicePlatform.android,
    );
    catalog = CatalogServiceImpl(
      TradesRepositoryImpl(db),
      serviceTypes,
      equipment,
      visits,
      catalogTransaction,
      session,
      syncState,
      status,
      serviceTypeName: (template) => 'Kopia ${template.name}',
    );
    sync = SyncServiceImpl(
      api,
      syncRepository = HookedSyncRepository(SyncRepositoryImpl(db)),
      syncState,
      syncTransaction,
      visits,
      equipment,
      serviceTypes,
      catalog,
      devices,
      session,
      status,
      reporting,
      online: (online = StreamController<bool>.broadcast()).stream,
      // Only the test's own sync() calls run.
      debounce: const Duration(hours: 1),
      firstRetry: const Duration(hours: 1),
    );
  });

  tearDown(() async {
    await sync.dispose();
    await online.close();
    await devices.dispose();
    await session.dispose();
    await status.dispose();
    await push.refreshes.close();
    await db.close();
  });

  Future<List<String>> ids(String table) async => [
    for (final row in await db.customSelect('SELECT id FROM $table ORDER BY id').get())
      row.read<String>('id'),
  ];

  Future<Map<String, Map<String, dynamic>>> outbox() async => {
    for (final row in await db.select(db.outbox).get())
      row.entityId: jsonDecode(row.payload) as Map<String, dynamic>,
  };

  Future<String?> serviceTypeOf(String equipmentId) async =>
      (await db
              .customSelect(
                'SELECT service_type_id AS s FROM equipment WHERE id = ?',
                variables: [Variable(equipmentId)],
              )
              .getSingle())
          .read<String>('s');

  group('a new account', () {
    Future<List<SyncStatus>> restoredStatuses() async {
      final seen = <SyncStatus>[];
      final subscription = sync.watchStatus().listen(seen.add);
      addTearDown(subscription.cancel);
      session.session = userA;
      await sync.sync();
      await pumpEventQueue();
      return seen.where((status) => status.restoredUserId != null).toList();
    }

    Future<void> storePulled() async {
      await syncState.write(SyncStateKey.userId, userA.userId);
      await syncState.write(SyncStateKey.lastPulledAt, cursor);
    }

    test('S20: a first pull without a catalogue restores with needsOnboarding set', () async {
      final restored = await restoredStatuses();

      expect(restored, isNotEmpty);
      expect(restored.map((status) => status.needsOnboarding), everyElement(isTrue));
      // The first-run screen makes the catalogue, not the sync.
      expect(await ids('service_types'), isEmpty);
      expect(await outbox(), isEmpty);
    });

    test('S21: a pull that brings service types restores without the flag, '
        'and so does init on that phone', () async {
      api.pullResponse = SyncPullResponse(
        serverNow: DateTime.utc(2026, 12, 4, 10),
        changes: {
          'service_types': [
            {
              'id': typeId,
              'name': 'Przegląd',
              'trade_id': null,
              'cycle_months': 12,
              'default_price_grosze': null,
              'template_key': null,
              'sort_order': 0,
              'is_archived': false,
              'created_at': cursor,
              'updated_at': cursor,
              'deleted_at': null,
            },
          ],
        },
      );

      final restored = await restoredStatuses();

      expect(await ids('service_types'), [typeId]);
      expect(restored.map((status) => status.needsOnboarding), everyElement(isFalse));
      status.status = const SyncStatus(needsOnboarding: true);
      await sync.init();
      expect(status.status.restoredUserId, userA.userId);
      expect(status.status.needsOnboarding, isFalse);
    });

    test('S23: init on a pulled, untouched phone sets the flag and copyDefaults clears it '
        'with no sync running', () async {
      await storePulled();
      // No session: init() starts no run.
      await sync.init();

      expect(status.status.restoredUserId, userA.userId);
      expect(status.status.needsOnboarding, isTrue);

      await catalog.copyDefaults([TradeTemplate.gas]);

      expect(status.status.needsOnboarding, isFalse);
      expect(api.pushed, isEmpty);
    });

    test('ensureDefaults clears the flag when a catalogue is here already', () async {
      await storePulled();
      session.session = userA;
      await catalog.copyDefaults([TradeTemplate.gas]);
      // As between a pull's commit and the sync's status change.
      status.status = const SyncStatus(needsOnboarding: true);

      await catalog.ensureDefaults();

      expect(status.status.needsOnboarding, isFalse);
      expect(await ids('trades'), hasLength(1));
    });

    test('a copy made while the sync asks isUntouched leaves the flag clear', () async {
      Future<void>? copy;
      serviceTypes.onFindByTemplate = (template) {
        if (template != ServiceTypeTemplate.gasInstallationCheck) return;
        // The root zone, as a tap has: the copy never joins the caller's transaction.
        copy ??= Zone.root.run(() => catalog.copyDefaults([TradeTemplate.chimney]));
      };
      // No init(): its session listener would queue a second run that clears the flag.
      session.session = userA;

      await sync.sync();
      await copy!;

      expect(status.status.needsOnboarding, isFalse);
      // The picked trade only.
      expect(await ids('trades'), hasLength(1));
    });

    test('a sign-out while the restore commits seeds nothing', () async {
      syncTransaction.onCommit = () {
        if (status.status.restoredUserId != null) session.session = null;
      };
      session.session = userA;

      await sync.sync();

      expect(session.session, isNull);
      expect(await ids('trades'), isEmpty);
      expect(await ids('service_types'), isEmpty);
      expect(await outbox(), isEmpty);
    });
  });

  group('a session that changes during the catalogue copy', () {
    setUp(() async {
      session.session = userA;
      await syncState.write(SyncStateKey.lastPulledAt, cursor);
    });

    for (final (change, next) in [('a sign-out', null), ('another account signing in', userB)]) {
      test('$change while ensureDefaults reads the catalogue seeds nothing', () async {
        status.status = const SyncStatus(needsOnboarding: true);
        serviceTypes.onFindByTemplate = (_) => session.session = next;

        await catalog.ensureDefaults();

        expect(session.session, next);
        expect(await ids('trades'), isEmpty);
        expect(await ids('service_types'), isEmpty);
        expect(await outbox(), isEmpty);
        expect(status.status.needsOnboarding, isTrue);
      });
    }

    test('an account switch while the copy waits for its transaction writes nothing', () async {
      final held = Completer<void>();
      final release = Completer<void>();
      late Future<void> holder;
      // The copy is past its first check here and asks for its transaction
      // next, behind this one.
      catalogTransaction.onRun = () => holder = TransactionRunnerImpl(db).run(() {
        held.complete();
        return release.future;
      });

      final copy = expectLater(
        catalog.copyDefaults(TradeTemplate.values),
        throwsA(isA<CatalogNotSyncedException>()),
      );
      await held.future;
      await pumpEventQueue();
      session.session = userB;
      release.complete();

      await copy;
      await holder;
      expect(await ids('trades'), isEmpty);
      expect(await ids('service_types'), isEmpty);
      expect(await outbox(), isEmpty);
    });

    test('a sign-out right after copyDefaults is called fails it and writes nothing', () async {
      status.status = const SyncStatus(needsOnboarding: true);

      final copy = catalog.copyDefaults(TradeTemplate.values);
      session.session = null;

      await expectLater(copy, throwsA(isA<CatalogNotSyncedException>()));
      expect(await ids('trades'), isEmpty);
      expect(await ids('service_types'), isEmpty);
      expect(await outbox(), isEmpty);
      expect(status.status.needsOnboarding, isTrue);
    });

    test('a sign-out during the writes keeps the ids of the user who started the copy', () async {
      serviceTypes.onFindByTemplate = (_) => session.session = null;

      await catalog.copyDefaults(TradeTemplate.values);

      expect(session.session, isNull);
      for (final (table, count) in [
        ('trades', TradeTemplate.values.length),
        ('service_types', ServiceTypeTemplate.values.length),
      ]) {
        final rows = await db.customSelect('SELECT id, template_key FROM $table').get();
        expect(rows, hasLength(count));
        for (final row in rows) {
          final key = row.read<String>('template_key');
          expect(row.read<String>('id'), const Uuid().v5(userA.userId, key), reason: key);
        }
      }
    });
  });

  test('a contact import that fails adds nothing', () async {
    final clients = ClientsRepositoryImpl(db);
    final service = ClientsServiceImpl(
      clients,
      MockEquipmentService(),
      MockVisitsService(),
      TransactionRunnerImpl(db),
      MockGeocodingService(),
      MockRemindersService(),
      const NoopAnalyticsService(),
    );

    await expectLater(
      service.importContacts(const [
        PickedContact(name: 'Anna Testowa', phone: '601 234 567'),
        PickedContact(name: ''),
      ]),
      throwsA(isA<ClientValidationException>()),
    );

    expect(await ids('clients'), isEmpty);
    expect(await outbox(), isEmpty);
  });

  group('deleting a client with reminders', () {
    late ClientsServiceImpl service;
    late RemindersRepositoryImpl reminders;
    late Client client;
    late Reminder pending;
    late Reminder sent;

    setUp(() async {
      final clients = ClientsRepositoryImpl(db);
      final transaction = TransactionRunnerImpl(db);
      reminders = RemindersRepositoryImpl(db);
      service = ClientsServiceImpl(
        clients,
        MockEquipmentService(),
        MockVisitsService(),
        transaction,
        MockGeocodingService(),
        RemindersServiceImpl(reminders, transaction),
        const NoopAnalyticsService(),
      );
      client = Client(id: 'c1', name: 'Jan Kowalski', createdAt: t0, updatedAt: t0);
      await clients.upsert(client);
      Reminder reminder(String id, ReminderStatus status) => Reminder(
        id: id,
        clientId: client.id,
        kind: ReminderKind.manual,
        sendAt: t0,
        phone: '+48601234567',
        body: 'Test',
        status: status,
        createdAt: t0,
        updatedAt: t0,
      );
      pending = reminder('r1', ReminderStatus.pending);
      sent = reminder('r2', ReminderStatus.sent);
      await reminders.upsert(pending);
      await reminders.upsert(sent);
      await db.delete(db.outbox).go();
    });

    test('S51: cancels the pending one, keeps the sent one and queues both changes', () async {
      await service.deleteClient(client.id);

      expect((await service.getClient(client.id)).isDeleted, isTrue);
      expect((await reminders.find(pending.id))!.status, ReminderStatus.cancelled);
      expect(await reminders.find(sent.id), sent);
      expect((await outbox()).keys, unorderedEquals([client.id, pending.id]));
    });

    test('S51: a cancel that fails leaves the client alive and the outbox empty', () async {
      await db.customStatement(
        'CREATE TEMP TRIGGER fail_cancel BEFORE INSERT ON reminders '
        "BEGIN SELECT RAISE(ABORT, 'disk I/O error'); END",
      );

      await expectLater(service.deleteClient(client.id), throwsA(anything));

      expect(await service.getClient(client.id), client);
      expect(await reminders.find(pending.id), pending);
      expect(await outbox(), isEmpty);
    });

    test('S52: restoring the client leaves the reminder cancelled', () async {
      await service.deleteClient(client.id);

      await service.restoreClient(client.id);

      expect((await service.getClient(client.id)).isDeleted, isFalse);
      expect((await reminders.find(pending.id))!.status, ReminderStatus.cancelled);
    });
  });

  group('a purge that fails inside its transaction', () {
    late ServiceType original;

    /// A's synced phone: trade t1, the default boiler service [typeId] on it,
    /// client c1 with live equipment e1 and deleted e2 on the type.
    setUp(() async {
      session.session = userA;
      await syncState.write(SyncStateKey.userId, userA.userId);
      await syncState.write(SyncStateKey.lastPulledAt, cursor);
      await TradesRepositoryImpl(db).upsert(
        Trade(id: 't1', name: 'Kotły', createdAt: t0, updatedAt: t0),
      );
      original = ServiceType(
        id: typeId,
        cycleMonths: 12,
        tradeId: 't1',
        defaultPriceGrosze: 25000,
        template: ServiceTypeTemplate.boilerService,
        sortOrder: 3,
        createdAt: t0,
        updatedAt: t0,
      );
      await serviceTypes.upsert(original);
      await ClientsRepositoryImpl(
        db,
      ).upsert(Client(id: 'c1', name: 'Jan Kowalski', createdAt: t0, updatedAt: t0));
      for (final (id, deletedAt) in [('e1', null), ('e2', t0)]) {
        await equipment.upsert(
          Equipment(
            id: id,
            clientId: 'c1',
            serviceTypeId: typeId,
            createdAt: t0,
            updatedAt: t0,
            deletedAt: deletedAt,
          ),
        );
      }
      await db.delete(db.outbox).go();
      // Fails the second pass, after the copy and the moved equipment are written.
      await db.customStatement(
        'CREATE TEMP TRIGGER fail_purge BEFORE DELETE ON service_types '
        "BEGIN SELECT RAISE(ABORT, 'disk I/O error'); END",
      );
    });

    test('from a push rolls back the acknowledgement: the batch stays pending', () async {
      final edited = t0.add(const Duration(days: 1));
      await ClientsRepositoryImpl(
        db,
      ).upsert(Client(id: 'c1', name: 'Jan Nowak', createdAt: t0, updatedAt: edited));
      api.pushResponse = const SyncPushResponse(
        purged: {
          'service_types': [typeId],
        },
      );

      await sync.sync();

      expect(api.pushed, hasLength(1));
      expect((await outbox()).keys, ['c1']);
      expect(await ids('service_types'), [typeId]);
      expect(await serviceTypeOf('e1'), typeId);
      expect(await syncState.read(SyncStateKey.lastPulledAt), cursor);
      expect(sync.status.lastError, SyncFailure.local);
    });

    test('from a pull rolls back the rows and the cursor; the next run recreates the type '
        'in use and moves its equipment', () async {
      api.pullResponse = SyncPullResponse(
        serverNow: DateTime.utc(2026, 12, 4, 10),
        purged: const {
          'service_types': [typeId],
        },
      );

      await sync.sync();

      expect(await outbox(), isEmpty);
      expect(await ids('service_types'), [typeId]);
      expect(await serviceTypeOf('e1'), typeId);
      expect(await syncState.read(SyncStateKey.lastPulledAt), cursor);
      expect(sync.status.lastError, SyncFailure.local);

      await db.customStatement('DROP TRIGGER fail_purge');
      await sync.sync();

      final copyId = const Uuid().v5(typeId, 'recreated');
      expect(await ids('service_types'), [copyId]);
      final copy = (await serviceTypes.find(copyId))!;
      expect(copy.template, isNull);
      expect(copy.name, 'Kopia boilerService');
      expect(
        (copy.tradeId, copy.cycleMonths, copy.defaultPriceGrosze, copy.sortOrder, copy.createdAt),
        (original.tradeId, 12, 25000, 3, t0),
      );
      expect(copy.isDeleted, isFalse);
      expect(await serviceTypeOf('e1'), copyId);
      expect(await serviceTypeOf('e2'), copyId);
      expect((await equipment.find('e2'))!.isDeleted, isTrue);
      final pending = await outbox();
      expect(pending.keys, unorderedEquals([copyId, 'e1', 'e2']));
      expect(pending[copyId]!['template_key'], isNull);
      expect(pending['e2']!['service_type_id'], copyId);
      expect(await syncState.read(SyncStateKey.lastPulledAt), '2026-12-04T10:00:00.000Z');
      expect(sync.status.lastError, isNull);
    });
  });

  group('after a deletion was sent', () {
    Map<String, dynamic> clientRow(String id, String name) => {
      'id': id,
      'name': name,
      'phone': null,
      'sms_opt_out': false,
      'created_at': cursor,
      'updated_at': cursor,
      'deleted_at': null,
    };

    SyncPullResponse pulled(String id) => SyncPullResponse(
      serverNow: DateTime.utc(2026, 12, 4, 10),
      changes: {
        'clients': [clientRow(id, 'Anna Testowa')],
      },
    );

    Future<Map<String, String>> syncStateRows() async => {
      for (final row in await db.select(db.syncState).get()) row.key: row.value,
    };

    Future<void> addClient(String id) => ClientsRepositoryImpl(
      db,
    ).upsert(Client(id: id, name: 'Jan Kowalski', createdAt: t0, updatedAt: t0));

    Future<void> expectWiped() async {
      for (final table in SyncRepository.tables) {
        expect(await db.customSelect('SELECT * FROM $table').get(), isEmpty, reason: table);
      }
      expect(await outbox(), isEmpty);
    }

    test('S299: the session ends: rows, unsent changes and sync_state but the device id '
        'go, and stay gone', () async {
      await syncState.write(SyncStateKey.deviceId, 'd1');
      session.session = userA;
      await sync.init();
      await sync.sync();
      await TradesRepositoryImpl(db).upsert(
        Trade(id: 't1', name: 'Kotły', createdAt: t0, updatedAt: t0),
      );
      await serviceTypes.upsert(
        ServiceType(id: typeId, name: 'Przegląd', cycleMonths: 12, createdAt: t0, updatedAt: t0),
      );
      await addClient('c1');
      await equipment.upsert(
        Equipment(id: 'e1', clientId: 'c1', serviceTypeId: typeId, createdAt: t0, updatedAt: t0),
      );
      expect(await outbox(), isNotEmpty);
      await sync.sendDeletion(() async {});

      session.session = null;
      // The service wipes by itself.
      await pumpEventQueue();

      await expectWiped();
      expect(await syncStateRows(), {'device_id': 'd1'});

      await sync.sync();
      online
        ..add(false)
        ..add(true);
      await pumpEventQueue();
      await expectWiped();
      expect(await syncStateRows(), {'device_id': 'd1'});
    });

    test('S302: the session ends during a pull with rows: the wipe comes after the run', () async {
      await syncState.write(SyncStateKey.userId, userA.userId);
      await syncState.write(SyncStateKey.deletionSentFor, userA.userId);
      await db.customStatement('CREATE TEMP TABLE gone (id TEXT)');
      await db.customStatement(
        'CREATE TEMP TRIGGER log_gone AFTER DELETE ON clients '
        'BEGIN INSERT INTO gone VALUES (OLD.id); END',
      );
      api
        ..pullResponse = pulled('c1')
        // Past the response's check: the rows are committed although the
        // session has ended.
        ..onPull = () async {
          syncTransaction.onRun = () {
            syncTransaction.onRun = null;
            session.session = null;
          };
        };
      session.session = userA;

      await sync.init();
      await pumpEventQueue();

      expect(await ids('gone'), ['c1']);
      await expectWiped();
      expect(await syncStateRows(), isEmpty);
    });

    test('S306: a new account signs in while the wipe runs: its first pull stays', () async {
      await syncState.write(SyncStateKey.userId, userA.userId);
      await syncState.write(SyncStateKey.deletionSentFor, userA.userId);
      await addClient('old');
      api.pullResponse = pulled('c2');
      // The first transaction is the wipe's.
      syncTransaction.onRun = () {
        syncTransaction.onRun = null;
        session.session = userB;
      };

      await sync.init();
      await pumpEventQueue();
      await sync.sync();

      expect(await ids('clients'), ['c2']);
      expect(await syncState.read(SyncStateKey.userId), userB.userId);
      expect(await syncState.read(SyncStateKey.deletionSentFor), isNull);
      expect(sync.isRestored, isTrue);
    });

    for (final (name, signsOutAgain) in [('a sign-in', false), ('a sign-in and out', true)]) {
      test('$name to the deleted account while its wipe runs rolls it back', () async {
        await syncState.write(SyncStateKey.userId, userA.userId);
        await syncState.write(SyncStateKey.deletionSentFor, userA.userId);
        await syncState.write(SyncStateKey.lastPulledAt, cursor);
        await addClient('c1');
        syncRepository.onWipe = () async {
          session.session = userA;
          if (signsOutAgain) session.session = null;
          // As during a real wipe's own waits, the listener hears it before the wipe ends.
          await pumpEventQueue();
        };

        await sync.init();
        await pumpEventQueue();
        await sync.sync();

        expect(syncRepository.wipes, 1);
        expect(sync.status.restoredUserId, userA.userId);
        expect(await ids('clients'), ['c1']);
        expect(await syncState.read(SyncStateKey.userId), userA.userId);
        // The unsent change: still waiting after a sign-out, pushed by the sign-in's run.
        if (signsOutAgain) {
          expect((await outbox()).keys, ['c1']);
        } else {
          expect(
            [
              for (final row in api.pushed.expand(
                (c) => c['clients'] ?? const <Map<String, dynamic>>[],
              ))
                row['id'],
            ],
            [
              'c1',
            ],
          );
        }
      });
    }

    test("the deleted account signs in while another account's wipe runs: "
        'it is rolled back', () async {
      await syncState.write(SyncStateKey.userId, userA.userId);
      await syncState.write(SyncStateKey.deletionSentFor, userA.userId);
      await addClient('c1');
      syncRepository.onWipe = () async {
        session.session = userA;
        await pumpEventQueue();
      };
      // A's own run cannot send, so its unsent change stays to be seen.
      api.onPush = () async => throw const SyncFailedException(SyncFailure.offline);
      session.session = userB;

      await sync.init();
      await pumpEventQueue();

      expect(syncRepository.wipes, 1);
      expect(await ids('clients'), ['c1']);
      expect((await outbox()).keys, ['c1']);
      expect(await syncState.read(SyncStateKey.userId), userA.userId);
    });

    test('S307: the owner goes while a pull waits: no row and no cursor are stored', () async {
      api
        ..pullResponse = pulled('c1')
        ..onPull = () => syncState.write(SyncStateKey.userId, null);
      session.session = userA;

      await sync.sync();

      expect(await ids('clients'), isEmpty);
      expect(await syncState.read(SyncStateKey.lastPulledAt), isNull);
      expect(sync.status.restoredUserId, isNull);
      expect(sync.status.lastError, isNull);
      expect(sync.status.isSyncing, isFalse);
    });

    test("S307: the owner goes while a push waits: the server's rows are not stored", () async {
      await syncState.write(SyncStateKey.userId, userA.userId);
      await addClient('c1');
      api
        ..pushResponse = SyncPushResponse(
          stale: {
            'clients': [
              {...clientRow('c1', 'Anna Testowa'), 'updated_at': cursor},
            ],
          },
        )
        ..onPush = () => syncState.write(SyncStateKey.userId, null);
      session.session = userA;

      await sync.sync();

      expect((await ClientsRepositoryImpl(db).find('c1'))!.name, 'Jan Kowalski');
      expect((await outbox()).keys, ['c1']);
      expect(await syncState.read(SyncStateKey.lastPulledAt), isNull);
    });

    test('S307: the owner goes after the pull is stored: the phone is not restored', () async {
      api.onPull = () async {
        syncTransaction.onCommit = () {
          syncTransaction.onCommit = null;
          unawaited(syncState.write(SyncStateKey.userId, null));
        };
      };
      session.session = userA;

      await sync.sync();

      expect(sync.status.restoredUserId, isNull);
    });
  });

  test('an account switch keeps the device id and registers the new account after the wipe; '
      'the first account back gets its own row again', () async {
    Future<void> settle() async {
      await sync.sync();
      await pumpEventQueue();
      // Pushes what the run and the devices service queued.
      await sync.sync();
    }

    List<String> pushedDevices() => [
      for (final changes in api.pushed)
        for (final row in changes['devices'] ?? const <Map<String, dynamic>>[]) row['id'] as String,
    ];

    session.session = userA;
    await sync.init();
    devices.init();
    await settle();
    final deviceId = (await syncState.read(SyncStateKey.deviceId))!;
    final rowA = const Uuid().v5(userA.userId, deviceId);
    expect(pushedDevices(), [rowA]);
    expect(await outbox(), isEmpty);

    session.session = userB;
    await pumpEventQueue();
    await settle();

    final rowB = const Uuid().v5(userB.userId, deviceId);
    expect(await syncState.read(SyncStateKey.userId), userB.userId);
    expect(await syncState.read(SyncStateKey.deviceId), deviceId);
    expect(await ids('devices'), [rowB]);
    expect(pushedDevices(), [rowA, rowB]);

    session.session = userA;
    await pumpEventQueue();
    await settle();

    expect(await ids('devices'), [rowA]);
    expect(pushedDevices(), [rowA, rowB, rowA]);
  });

  test('S453, S454: two refusals in a row show, a push with no answer aside, until the row '
      'is written again', () async {
    final clients = ClientsRepositoryImpl(db);
    Client client(String name) => Client(id: typeId, name: name, createdAt: t0, updatedAt: t0);
    session.session = userA;
    await sync.init();
    await sync.sync();

    Future<bool> run(String code) async {
      api.pushResponse = SyncPushResponse(
        rejected: {
          'clients': [RejectedRow(id: typeId, code: code, message: 'no')],
        },
      );
      await sync.sync();
      await pumpEventQueue();
      return status.status.hasRefusedChanges;
    }

    await clients.upsert(client('Jan'));
    expect(await run('23514'), isFalse);
    api.onPush = () async => throw const SyncFailedException(SyncFailure.offline);
    expect(await run('23514'), isFalse);
    api.onPush = null;
    expect(await run('23514'), isTrue);

    await clients.upsert(client('Jan Nowak'));
    await pumpEventQueue();
    expect(status.status.hasRefusedChanges, isFalse);

    expect(await run('23503'), isFalse);
    expect(await run('23503'), isFalse);
  });
}
