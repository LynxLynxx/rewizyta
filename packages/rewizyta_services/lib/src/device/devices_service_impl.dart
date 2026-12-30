import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';
import 'package:rewizyta_services/src/common/stamp_after.dart';
import 'package:rewizyta_services/src/device/devices_service.dart';
import 'package:rewizyta_services/src/push/push_notifications_service.dart';
import 'package:rewizyta_services/src/reporting/reporting_service.dart';
import 'package:rewizyta_services/src/sync/sync_status_observer.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:uuid/uuid.dart';

/// The row id is `UUID v5(namespace: user id, name: sync_state.device_id)`:
/// stable per phone and account, and another account on the same phone gets
/// another id (the server's key is global). The row is written only while
/// the phone holds the session's account (`SyncStatus.restoredUserId`, the
/// sync's own gate), so a wipe that adopts another account registers it as
/// soon as its first pull lands. Sign-out writes nothing: a deletion could
/// not reach the server without that account's session.
final class DevicesServiceImpl(
  final PushNotificationsService _push,
  final DevicesRepository _devices,
  final SyncStateRepository _syncState,
  final TransactionRunner _transaction,
  final UserSessionObserver _session,
  final SyncStatusObserver _status,
  final ReportingService _reporting, {
  required DevicePlatform platform,
  DateTime Function()? now,
}) implements DevicesService {
  final DevicePlatform _platform = platform;
  final DateTime Function() _now = now ?? DateTime.timestamp;
  static const _uuid = Uuid();

  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Runs one after another; each reads the latest session and token.
  Future<void> _queue = Future.value();
  String? _token;

  @override
  void init() {
    _subscriptions
      ..add(_session.watchSession().listen((_) => _enqueue()))
      // A first pull landing (a restore, or a wipe for another account): no
      // session event follows a wipe. Changes only: the session covers the start.
      ..add(
        _status
            .watchStatus()
            .map((status) => status.restoredUserId)
            .distinct()
            .skip(1)
            .where((userId) => userId != null)
            .listen((_) => _enqueue()),
      )
      ..add(
        _push.onTokenRefresh.listen((token) {
          _token = token;
          _enqueue();
        }),
      );
  }

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _queue;
  }

  @override
  Future<void> applyPurged(Iterable<String> ids) {
    final purged = ids.toSet();
    return _queue = _queue.then((_) async {
      try {
        final userId = _session.session?.userId;
        final deviceId = await _syncState.read(SyncStateKey.deviceId);
        if (userId == null || deviceId == null) return;
        if (!purged.contains(_uuid.v5(userId, deviceId))) return;
        // Minted now, token or not: the old id must never be written again.
        await _syncState.write(SyncStateKey.deviceId, _uuid.v4());
      } on Object catch (error, st) {
        unawaited(_reporting.recordError(error, st, reason: 'devices'));
        return;
      }
      await _register();
    });
  }

  void _enqueue() => _queue = _queue.then((_) => _register());

  /// Writes the signed-in account's row when it is missing, deleted or holds
  /// another token; a start with nothing new writes nothing.
  Future<void> _register() async {
    try {
      if (_session.session == null) return;
      var token = _token;
      if (token == null) {
        final fetched = await _push.getToken();
        // A refresh that landed during the call is newer.
        token = _token ??= fetched;
      }
      if (token == null) return;
      await _transaction.run(() async {
        // Read after the token is in hand: the session may have ended or
        // changed meanwhile. Only once this account's first pull landed
        // here: before it, a wipe for this account would drop the row, and
        // the sync refuses another account's session.
        final userId = _session.session?.userId;
        if (userId == null || userId != _status.status.restoredUserId) return;
        final id = _uuid.v5(userId, await _deviceId());
        final row = await _devices.find(id);
        if (row != null && !row.isDeleted && row.pushToken == token) return;
        final now = _now();
        await _devices.upsert(
          row?.copyWith(
                pushToken: Optional(token),
                updatedAt: stampAfter(row.updatedAt, now),
                deletedAt: const Optional.empty(),
              ) ??
              Device(
                id: id,
                platform: _platform,
                pushToken: token,
                createdAt: now,
                updatedAt: now,
              ),
        );
      });
    } on Object catch (error, st) {
      unawaited(_reporting.recordError(error, st, reason: 'devices'));
    }
  }

  /// This phone's id, minted on first use.
  Future<String> _deviceId() async {
    final stored = await _syncState.read(SyncStateKey.deviceId);
    if (stored != null) return stored;
    final minted = _uuid.v4();
    await _syncState.write(SyncStateKey.deviceId, minted);
    return minted;
  }
}
