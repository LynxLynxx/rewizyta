import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

/// A push adapter whose token the test sets and rotates; with [pending],
/// `getToken()` waits for the test to complete it.
final class FakePushNotificationsService() implements PushNotificationsService {
  String? token;
  Completer<String?>? pending;
  final refreshes = StreamController<String>.broadcast();

  @override
  Future<String?> getToken() => pending?.future ?? Future.value(token);

  @override
  Stream<String> get onTokenRefresh => refreshes.stream;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Stream<PushMessage> get onMessage => const Stream.empty();

  @override
  Stream<PushMessage> get onMessageOpened => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

/// `devices` in memory; [upserts] records every write and [inTransaction]
/// whether it ran inside [transaction].
final class FakeDevicesRepository(final FakeTransactionRunner transaction)
    implements DevicesRepository {
  final rows = <String, Device>{};
  final upserts = <Device>[];
  final inTransaction = <bool>[];
  bool fails = false;

  @override
  Future<Device?> find(String id) async => rows[id];

  @override
  Future<void> upsert(Device device) async {
    if (fails) throw StateError('disk full');
    upserts.add(device);
    inTransaction.add(transaction.isRunning);
    rows[device.id] = device;
  }
}

void main() {
  const userA = UserSession(userId: 'a3c2f1d4-5b6e-4f70-8a91-b2c3d4e5f607');
  const userB = UserSession(userId: 'b4d3e2c1-6a5f-4e81-9b02-c3d4e5f6a718');
  const deviceId = '0c5f4e3d-2b1a-4c9d-8e7f-6a5b4c3d2e1f';
  // Computed outside Dart: uuid5(UUID(user id), deviceId).
  const rowA = '2fffa535-7ff5-513d-993c-6d981c0b28b5';
  const rowB = 'dea17123-ef32-5214-99dd-da3b7ec58beb';
  final t0 = DateTime.utc(2026, 12, 3, 9);
  late DateTime now;
  late FakePushNotificationsService push;
  late FakeDevicesRepository devices;
  late FakeTransactionRunner transaction;
  late FakeSyncStateRepository syncState;
  late UserSessionObserverImpl session;
  late SyncStatusObserverImpl status;
  late MockReportingService reporting;
  final services = <DevicesServiceImpl>[];

  setUpAll(() => registerFallbackValue(StackTrace.empty));

  /// A started service; a second call is the next app start.
  DevicesServiceImpl start() {
    final service = DevicesServiceImpl(
      push,
      devices,
      syncState,
      transaction,
      session,
      status,
      reporting,
      platform: DevicePlatform.android,
      now: () => now,
    )..init();
    services.add(service);
    return service;
  }

  setUp(() {
    now = t0;
    push = FakePushNotificationsService();
    transaction = FakeTransactionRunner();
    devices = FakeDevicesRepository(transaction);
    syncState = FakeSyncStateRepository(transaction: transaction);
    session = UserSessionObserverImpl();
    // The phone holds A's data unless a test says otherwise.
    status = SyncStatusObserverImpl()..status = SyncStatus(restoredUserId: userA.userId);
    reporting = MockReportingService();
    when(
      () => reporting.recordError(any(), any(), reason: any(named: 'reason')),
    ).thenAnswer((_) async {});
    syncState.values[SyncStateKey.deviceId] = deviceId;
  });

  tearDown(() async {
    for (final service in services) {
      await service.dispose();
    }
    services.clear();
    await push.refreshes.close();
    await session.dispose();
    await status.dispose();
  });

  group('init', () {
    test('a token while signed in writes the row under the account and phone id', () async {
      session.session = userA;
      push.token = 'test-token-1';

      start();
      await pumpEventQueue();

      expect(devices.upserts, [
        Device(
          id: rowA,
          platform: DevicePlatform.android,
          pushToken: 'test-token-1',
          createdAt: t0,
          updatedAt: t0,
        ),
      ]);
      expect(devices.inTransaction, [true]);
    });

    test('mints the phone id once, in the transaction, and keeps it', () async {
      syncState.values.remove(SyncStateKey.deviceId);
      session.session = userA;
      push.token = 'test-token-1';

      start();
      await pumpEventQueue();

      final minted = syncState.values[SyncStateKey.deviceId];
      expect(minted, matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-4')));
      expect(syncState.inTransaction[SyncStateKey.deviceId], isTrue);

      push.refreshes.add('test-token-2');
      await pumpEventQueue();
      expect(syncState.values[SyncStateKey.deviceId], minted);
      expect(devices.upserts.map((d) => d.id).toSet(), hasLength(1));
    });

    test('a token refresh updates the same row and keeps its creation time', () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      now = t0.add(const Duration(days: 30));
      push.refreshes.add('test-token-2');
      await pumpEventQueue();

      final row = devices.upserts.last;
      expect(devices.upserts, hasLength(2));
      expect((row.id, row.pushToken), (rowA, 'test-token-2'));
      expect((row.createdAt, row.updatedAt), (t0, now));
    });

    test('writes nothing when nothing changed, on a refresh or a restart', () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      push.refreshes.add('test-token-1');
      start();
      await pumpEventQueue();

      expect(devices.upserts, hasLength(1));
    });

    test('a sign-out writes nothing, and the next sign-in brings the refreshed token', () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      session.session = null;
      await pumpEventQueue();
      push.refreshes.add('test-token-2');
      await pumpEventQueue();
      expect(devices.upserts, hasLength(1));

      session.session = userA;
      await pumpEventQueue();
      expect(devices.upserts, hasLength(2));
      expect((devices.upserts.last.id, devices.upserts.last.pushToken), (rowA, 'test-token-2'));
    });

    test('the same account back with the same token writes nothing', () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      session.session = null;
      await pumpEventQueue();
      session.session = userA;
      await pumpEventQueue();

      expect(devices.upserts, hasLength(1));
    });

    test('restores a deleted row', () async {
      devices.rows[rowA] = Device(
        id: rowA,
        platform: DevicePlatform.android,
        pushToken: 'test-token-1',
        createdAt: t0,
        updatedAt: t0,
        deletedAt: t0,
      );
      now = t0.add(const Duration(days: 1));
      session.session = userA;
      push.token = 'test-token-1';

      start();
      await pumpEventQueue();

      final row = devices.upserts.single;
      expect((row.isDeleted, row.createdAt, row.updatedAt), (false, t0, now));
    });

    test('a second account on the phone gets its own id', () async {
      status.status = SyncStatus(restoredUserId: userB.userId);
      session.session = userB;
      push.token = 'test-token-1';

      start();
      await pumpEventQueue();

      expect(devices.upserts.single.id, rowB);
    });

    test("writes nothing for a session of another account than the phone's", () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      session.session = userB;
      await pumpEventQueue();

      expect(devices.upserts.map((d) => d.id), [rowA]);
      expect(devices.rows[rowA]!.isDeleted, isFalse);
    });

    test("waits for the account's first pull on this phone, then writes", () async {
      status.status = const SyncStatus();
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();
      expect(devices.upserts, isEmpty);

      status.status = SyncStatus(restoredUserId: userA.userId);
      await pumpEventQueue();

      expect(devices.upserts.map((d) => d.id), [rowA]);
    });

    test('an account switch registers the new account once a wipe adopts it, '
        'with the same phone id; the first account back gets its own row again', () async {
      session.session = userA;
      push.token = 'test-token-1';
      start();
      await pumpEventQueue();

      // B signs in: nothing until the sync wipes A's data and B's first pull lands.
      session.session = userB;
      await pumpEventQueue();
      status.status = const SyncStatus();
      await pumpEventQueue();
      expect(devices.upserts.map((d) => d.id), [rowA]);
      devices.rows.clear(); // the wipe; it keeps sync_state.device_id
      status.status = SyncStatus(restoredUserId: userB.userId);
      await pumpEventQueue();
      expect(devices.upserts.map((d) => d.id), [rowA, rowB]);

      session.session = userA;
      status.status = const SyncStatus();
      devices.rows.clear();
      status.status = SyncStatus(restoredUserId: userA.userId);
      await pumpEventQueue();

      expect(devices.upserts.map((d) => d.id), [rowA, rowB, rowA]);
      expect(syncState.values[SyncStateKey.deviceId], deviceId);
    });

    test('writes nothing without a session', () async {
      push.token = 'test-token-1';

      start();
      push.refreshes.add('test-token-2');
      await pumpEventQueue();

      expect(devices.upserts, isEmpty);
    });

    test('writes nothing without a token (the no-op adapter)', () async {
      session.session = userA;

      start();
      await pumpEventQueue();

      expect(devices.upserts, isEmpty);
      expect(syncState.values[SyncStateKey.deviceId], deviceId);
    });

    test('asks for the token again on the next event after none', () async {
      session.session = userA;
      start();
      await pumpEventQueue();

      push.token = 'test-token-1';
      session
        ..session = null
        ..session = userA;
      await pumpEventQueue();

      expect(devices.upserts.single.pushToken, 'test-token-1');
    });

    test('keeps a refresh that lands while the token is being fetched', () async {
      final pending = push.pending = Completer();
      session.session = userA;
      start();
      await pumpEventQueue();

      push.refreshes.add('test-token-2');
      await pumpEventQueue();
      pending.complete('test-token-1');
      await pumpEventQueue();

      // The fetched token is older: it never reaches the outbox.
      expect(devices.upserts.map((d) => d.pushToken), ['test-token-2']);
    });

    test('writes nothing when the session ends while the token is fetched', () async {
      final pending = push.pending = Completer();
      session.session = userA;
      start();
      await pumpEventQueue();

      session.session = null;
      pending.complete('test-token-1');
      await pumpEventQueue();

      expect(devices.upserts, isEmpty);
    });

    test('runs overlapping events one after another', () async {
      session.session = userA;
      push.token = 'test-token-1';

      start();
      push.refreshes.add('test-token-1');
      await pumpEventQueue();

      expect(devices.upserts, hasLength(1));
    });

    test('reports a failed write and writes on the next event', () async {
      session.session = userA;
      push.token = 'test-token-1';
      devices.fails = true;

      start();
      await pumpEventQueue();
      verify(
        () => reporting.recordError(any(that: isA<StateError>()), any(), reason: 'devices'),
      ).called(1);

      devices.fails = false;
      push.refreshes.add('test-token-2');
      await pumpEventQueue();
      expect(devices.upserts.single.pushToken, 'test-token-2');
    });

    test('reports a failed token fetch and asks again on the next event', () async {
      final pending = push.pending = Completer();
      session.session = userA;
      start();
      await pumpEventQueue();

      pending.completeError(StateError('no network'));
      await pumpEventQueue();
      verify(
        () => reporting.recordError(any(that: isA<StateError>()), any(), reason: 'devices'),
      ).called(1);

      push
        ..pending = null
        ..token = 'test-token-1';
      session
        ..session = null
        ..session = userA;
      await pumpEventQueue();
      expect(devices.upserts.single.pushToken, 'test-token-1');
    });
  });

  group('applyPurged', () {
    test("this phone's row purged: a new phone id and a new row", () async {
      session.session = userA;
      push.token = 'test-token-1';
      final service = start();
      await pumpEventQueue();
      devices.rows.clear();

      await service.applyPurged([rowA]);

      final minted = syncState.values[SyncStateKey.deviceId]!;
      expect(minted, isNot(deviceId));
      expect(devices.upserts, hasLength(2));
      expect(devices.upserts.last.id, isNot(rowA));
      expect(devices.upserts.last.pushToken, 'test-token-1');
    });

    test('mints the new phone id even without a token', () async {
      session.session = userA;
      final service = start();
      await pumpEventQueue();

      await service.applyPurged([rowA]);

      expect(syncState.values[SyncStateKey.deviceId], isNot(deviceId));
      expect(devices.upserts, isEmpty);
    });

    test("another phone's row, or another account's, changes nothing", () async {
      session.session = userA;
      push.token = 'test-token-1';
      final service = start();
      await pumpEventQueue();

      await service.applyPurged([rowB, '1c6b7d2f-3a4e-4f60-9bac-1d2e3f4a5b6c']);

      expect(syncState.values[SyncStateKey.deviceId], deviceId);
      expect(devices.upserts, hasLength(1));
    });

    test('signed out, changes nothing', () async {
      final service = start();

      await service.applyPurged([rowA]);

      expect(syncState.values[SyncStateKey.deviceId], deviceId);
    });
  });

  group('dispose', () {
    test('stops listening', () async {
      session.session = userA;
      final service = start();
      await pumpEventQueue();

      await service.dispose();
      push.token = 'test-token-1';
      push.refreshes.add('test-token-1');
      session
        ..session = null
        ..session = userA;
      await pumpEventQueue();

      expect(devices.upserts, isEmpty);
    });
  });
}
