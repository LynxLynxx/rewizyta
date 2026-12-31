import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';
import 'package:rewizyta_services/src/catalog/catalog_service.dart';
import 'package:rewizyta_services/src/device/devices_service.dart';
import 'package:rewizyta_services/src/due/due_date_updater.dart';
import 'package:rewizyta_services/src/reporting/reporting_service.dart';
import 'package:rewizyta_services/src/sync/sync_api.dart';
import 'package:rewizyta_services/src/sync/sync_service.dart';
import 'package:rewizyta_services/src/sync/sync_status_observer.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// `online` is the connection as the app sees it (`connectivity_plus`), true
/// when any network is up, and is kept in the status as `isOnline`; a return
/// to true after false starts a run.
final class SyncServiceImpl(
  final SyncApi _api,
  final SyncRepository _repository,
  final SyncStateRepository _syncState,
  final TransactionRunner _transaction,
  VisitsRepository visits,
  EquipmentRepository equipment,
  ServiceTypesRepository serviceTypes,
  final CatalogService _catalog,
  final DevicesService _devices,
  final UserSessionObserver _session,
  final SyncStatusObserver _status,
  final ReportingService _reporting, {
  required Stream<bool> online,
  int batchSize = 500,
  Duration debounce = const Duration(seconds: 2),
  Duration firstRetry = const Duration(seconds: 5),
  Duration maxRetry = const Duration(minutes: 5),
  Duration wipeRetry = const Duration(seconds: 1),
  DateTime Function()? now,
}) implements SyncService {
  final DueDateUpdater _due = DueDateUpdater(visits, equipment, serviceTypes);
  final Stream<bool> _online = online;
  final int _batchSize = batchSize;
  final Duration _debounce = debounce;
  final Duration _firstRetry = firstRetry;
  final Duration _maxRetry = maxRetry;
  final Duration _wipeRetry = wipeRetry;
  final DateTime Function() _now = now ?? DateTime.timestamp;

  final _subscriptions = <StreamSubscription<Object?>>[];

  /// The gate: completes when every turn asked for so far has ended. Null when
  /// no one holds or waits for it.
  Future<void>? _tail;

  /// The run that waits for its turn, so a [sync] call can join it. Null once
  /// it starts, and once something else queues behind it.
  Future<void>? _queuedRun;
  bool _runAgain = false;
  Timer? _wipeTimer;
  Completer<void>? _wipeWait;

  /// Accounts that signed in while the app runs and whose deletion marker is
  /// not removed yet. An id leaves once the removal is committed, or when a
  /// deletion request of that account succeeds.
  final _returned = <String>{};
  bool _isDisposed = false;
  Timer? _writeTimer;
  Timer? _retryTimer;
  int _failures = 0;

  /// The newest outbox id seen; null until the outbox first reports.
  int? _newestId;

  /// The account whose user agreed to discard another account's unsent
  /// changes ([wipeOtherAccount]); the next run of that account wipes them.
  String? _discardFor;

  @override
  Future<void> init() async {
    try {
      final owner = await _syncState.read(SyncStateKey.userId);
      final pulledAt = await _syncState.read(SyncStateKey.lastPulledAt);
      final restored = pulledAt == null ? null : owner;
      final needsOnboarding = restored != null && await _catalog.isUntouched();
      _status.status = _status.status.copyWith(
        restoredUserId: Optional(restored),
        needsOnboarding: needsOnboarding,
      );
    } on Object catch (error, st) {
      // Counts as not restored: the restore screen, never another account's
      // data, and the app still starts.
      unawaited(_reporting.recordError(error, st, reason: 'sync init'));
    }
    // The first event is the session that was there already, not a sign-in.
    var isStart = true;
    String? previous;
    _subscriptions
      ..add(
        _session.watchSession().listen((session) {
          final userId = session?.userId;
          // A session ended, or the app started without one. Queued before the
          // next session's run.
          if (previous == null ? isStart && userId == null : previous != userId) {
            unawaited(wipeDeletedAccount());
          }
          if (!isStart && userId != null && userId != previous) _returned.add(userId);
          isStart = false;
          previous = userId;
          // A new session never starts from the previous one's failure or
          // its backoff.
          _failures = 0;
          _status.status = _status.status.copyWith(lastError: const Optional.empty());
          if (session == null) {
            _discardFor = null;
            _cancelTimers();
          } else {
            unawaited(sync());
          }
        }),
      )
      ..add(
        _online.listen(
          (isOnline) {
            final wasOnline = _status.status.isOnline;
            _status.status = _status.status.copyWith(isOnline: isOnline);
            if (isOnline && !wasOnline) unawaited(sync());
          },
          // A failed check keeps the last known state; unhandled, it would be
          // recorded as a crash.
          onError: (Object error, StackTrace st) {
            unawaited(_reporting.recordError(error, st, reason: 'connectivity'));
          },
        ),
      )
      ..add(_repository.watchOutbox().listen(_onOutbox));
  }

  @override
  SyncStatus get status => _status.status;

  @override
  Stream<SyncStatus> watchStatus() => _status.watchStatus();

  @override
  bool get isRestored {
    final userId = _session.session?.userId;
    return userId != null && userId == _status.status.restoredUserId;
  }

  @override
  Future<void> wipeOtherAccount() {
    // Through a run, so the wipe never interleaves with one.
    _discardFor = _session.session?.userId;
    return sync();
  }

  @override
  Future<void> sync() {
    if (_isDisposed || _session.session == null) return Future.value();
    final queued = _queuedRun;
    if (queued != null) return queued;
    late final Future<void> run;
    run = _turn(() async {
      if (identical(_queuedRun, run)) _queuedRun = null;
      if (_isDisposed) return false;
      _retryTimer?.cancel();
      _runAgain = false;
      await _run();
      return _runAgain;
      // A turn of its own, so a waiting wipe goes first.
    }).then((again) => again ? sync() : null);
    return _queuedRun = run;
  }

  @override
  Future<bool> isDeletionSent() async {
    final userId = _session.session?.userId;
    if (userId == null || _returned.contains(userId)) return false;
    return await _syncState.read(SyncStateKey.deletionSentFor) == userId;
  }

  @override
  Future<void> sendDeletion(Future<void> Function() send) {
    final userId = _session.session?.userId;
    void ensureSameUser() {
      if (userId == null || _isDisposed || _session.session?.userId != userId) {
        throw const AccountFailedException(AccountFailure.unauthorized);
      }
    }

    _queuedRun = null;
    return _turn(() async {
      ensureSameUser();
      await _transaction.run(() async {
        ensureSameUser();
        await _syncState.write(SyncStateKey.deletionSentFor, userId);
      });
      // An earlier sign-in says nothing about this deletion.
      _returned.remove(userId);
      await send();
      // The request succeeded, so a sign-in made while it was out proves nothing.
      _returned.remove(userId);
    });
  }

  @override
  Future<void> forgetDeletion() => _syncState.write(SyncStateKey.deletionSentFor, null);

  @override
  Future<void> wipeDeletedAccount() {
    _queuedRun = null;
    return _turn(_wipeDeleted);
  }

  @override
  Future<void> dispose() async {
    _isDisposed = true;
    _cancelTimers();
    _wipeTimer?.cancel();
    if (_wipeWait case final wait? when !wait.isCompleted) wait.complete();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _tail;
  }

  /// Runs [action] once every earlier turn has ended: runs, deletion requests
  /// and wipes never overlap.
  Future<T> _turn<T>(Future<T> Function() action) {
    final previous = _tail;
    final result = previous == null ? Future.microtask(action) : previous.then((_) => action());
    late final Future<void> done;
    done = result.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_tail, done)) _tail = null;
    });
    _tail = done;
    return result;
  }

  /// Three tries, because another engine can hold the database for a moment.
  /// After the last one the marker stays for the next start.
  Future<void> _wipeDeleted() async {
    for (var attempt = 1; !_isDisposed; attempt++) {
      try {
        await _forgetReturned();
        final wiped = await _transaction.run(() async {
          final deleted = await _syncState.read(SyncStateKey.deletionSentFor);
          if (deleted == null) return false;
          bool isStillThere() => deleted == _session.session?.userId || _returned.contains(deleted);
          if (isStillThere()) return false;
          final owner = await _syncState.read(SyncStateKey.userId);
          // Another account's data: the deletion was not of what is here.
          if (owner != null && owner != deleted) return false;
          await _repository.wipe();
          // A sign-in while the wipe ran: roll it back, its unsent changes are here.
          if (isStillThere()) throw const _Returned();
          return true;
        });
        if (wiped) _clearRestored();
        return;
      } on _Returned {
        return;
      } on Object catch (error, st) {
        if (attempt == 3) {
          unawaited(_reporting.recordError(error, st, reason: 'sync wipe of a deleted account'));
          return;
        }
        if (_isDisposed) return;
        final wait = _wipeWait = Completer<void>();
        _wipeTimer = Timer(_wipeRetry, wait.complete);
        await wait.future;
      }
    }
  }

  /// Removes the marker of an account that signed in: it is still there.
  Future<void> _forgetReturned() async {
    if (_returned.isEmpty) return;
    final returned = {..._returned};
    await _transaction.run(() => _removeMarker(returned));
    _returned.removeAll(returned);
  }

  Future<void> _removeMarker(Set<String> accounts) async {
    if (accounts.contains(await _syncState.read(SyncStateKey.deletionSentFor))) {
      await _syncState.write(SyncStateKey.deletionSentFor, null);
    }
  }

  void _clearRestored() {
    _status.status = _status.status.copyWith(
      restoredUserId: const Optional.empty(),
      needsOnboarding: false,
    );
  }

  /// Every write adds an outbox entry with a new id, even one replacing a
  /// pending entry, so a rising id is a local write. The bookkeeping of a
  /// failed push changes no id and never triggers a run.
  void _onOutbox(({int count, int? lastId}) outbox) {
    _status.status = _status.status.copyWith(pendingCount: outbox.count);
    final id = outbox.lastId ?? 0;
    final newest = _newestId;
    _newestId = math.max(id, newest ?? 0);
    if (newest == null || id <= newest || _session.session == null) return;
    _writeTimer?.cancel();
    _writeTimer = Timer(_debounce, () => unawaited(sync()));
  }

  Future<void> _run() async {
    final userId = _session.session?.userId;
    if (userId == null) return;
    _status.status = _status.status.copyWith(isSyncing: true);
    try {
      await _forgetReturned();
      await _checkAccount(userId);
      // A push the server fails as a whole must not keep the phone from
      // pulling; the run still counts as failed.
      SyncFailedException? pushFailure;
      try {
        await _push(userId);
      } on SyncFailedException catch (error) {
        pushFailure = error;
      }
      await _pull(userId);
      if (pushFailure != null) throw pushFailure;
      _failures = 0;
      _status.status = _status.status.copyWith(isSyncing: false, lastError: const Optional.empty());
    } on _SignedOut {
      _status.status = _status.status.copyWith(isSyncing: false);
    } on Object catch (error, st) {
      final SyncFailure failure;
      switch (error) {
        case _OtherAccount():
          failure = SyncFailure.otherAccount;
        case SyncFailedException():
          failure = error.failure;
        default:
          // A local fault (the database); the outbox keeps everything.
          // Shown, so the restore screen says so instead of spinning.
          unawaited(_reporting.recordError(error, st, reason: 'sync'));
          failure = SyncFailure.local;
      }
      // A run whose session ended or changed meanwhile fails like a
      // sign-out: the next session neither shows its failure nor waits for
      // its retry.
      if (_session.session?.userId != userId) {
        _status.status = _status.status.copyWith(isSyncing: false);
        return;
      }
      _status.status = _status.status.copyWith(isSyncing: false, lastError: Optional(failure));
      // Only the user changes another account's data (wipeOtherAccount, a
      // sign-out); no retry.
      if (failure != SyncFailure.otherAccount) _retryLater();
    }
  }

  /// The local tables hold one account's rows. The first run records whose;
  /// a session of another account never pushes them into its own. Another
  /// account's data is wiped first, in the same transaction as the new
  /// owner: at once when all of it reached the server, after the user agreed
  /// ([wipeOtherAccount]) when changes are unsent. A phone with no owner (a
  /// fresh install) keeps its rows and pushes them. Data of an account whose
  /// deletion was sent is wiped without the question.
  Future<void> _checkAccount(String userId) async {
    if (await _syncState.read(SyncStateKey.userId) == userId) return;
    final discard = _discardFor == userId;
    await _transaction.run(() async {
      final owner = await _syncState.read(SyncStateKey.userId);
      final deleted = await _syncState.read(SyncStateKey.deletionSentFor);
      final isAbandoned =
          deleted != null && deleted != userId && (owner == null || owner == deleted);
      if (owner != null || isAbandoned) {
        // Checked in the transaction, so a late write is never wiped unseen.
        if (!discard && !isAbandoned && (await _repository.pending(limit: 1)).isNotEmpty) {
          _reporting.log('sync refused: another account has unsent changes');
          throw const _OtherAccount();
        }
        await _repository.wipe();
      }
      await _syncState.write(SyncStateKey.userId, userId);
      _ensureSignedIn(userId);
    });
    if (discard) _discardFor = null;
    _clearRestored();
  }

  Future<void> _push(String userId) async {
    OutboxEntry? after;
    while (true) {
      final batch = await _repository.pending(limit: _batchSize, after: after);
      if (batch.isEmpty) return;
      after = batch.last;
      final changes = <String, List<Map<String, dynamic>>>{};
      for (final entry in batch) {
        (changes[entry.entity] ??= []).add(entry.payload);
      }
      final SyncPushResponse response;
      try {
        // Narrows the window for a session switch; the HTTP client still
        // awaits the token at send time, so the real gate is the server,
        // which writes every row under the caller's `auth.uid()`.
        _ensureSignedIn(userId);
        response = await _api.push(changes);
      } on SyncFailedException catch (error) {
        await _repository.recordFailures({for (final entry in batch) entry.id: error.failure.name});
        rethrow;
      }
      _ensureSignedIn(userId);
      final rejected = {
        for (final MapEntry(key: table, value: rows) in response.rejected.entries)
          for (final row in rows) (table, row.id): '${row.code}: ${row.message}',
      };
      final skipped = await _transaction.run(() async {
        await _ensureOwner(userId);
        // A deleted account gets every row rejected, so one stored row shows
        // that it is there.
        final notStored = {
          ...rejected.keys,
          for (final MapEntry(key: table, value: rows) in response.stale.entries)
            for (final row in rows) (table, row[table == 'profiles' ? 'user_id' : 'id']),
          for (final MapEntry(key: table, value: ids) in response.purged.entries)
            for (final id in ids) (table, id),
        };
        if (batch.any((entry) => !notStored.contains((entry.entity, entry.entityId)))) {
          await _removeMarker({userId});
        }
        final errors = {
          for (final entry in batch) entry.id: ?rejected[(entry.entity, entry.entityId)],
        };
        await _repository.recordFailures(errors);
        await _repository.acknowledge([
          for (final entry in batch)
            if (!errors.containsKey(entry.id)) entry.id,
        ]);
        // After the acknowledgement, so only a write made during the push
        // keeps its row from the server's version.
        final skipped = await _stored(await _repository.applyStale(response.stale));
        await _applyPurged(response.purged);
        return skipped;
      });
      _applyDevicesPurged(response.purged);
      _report(skipped);
      if (response.purged.values.any((ids) => ids.isNotEmpty)) {
        // The purge may have queued rows (a recreated service type, its
        // equipment, rewritten links) before `after`: the next run sends
        // them from the start, parents first.
        _runAgain = true;
        return;
      }
    }
  }

  Future<void> _pull(String userId) async {
    final since = await _syncState.read(SyncStateKey.lastPulledAt);
    _ensureSignedIn(userId);
    final response = await _api.pull(since == null ? null : DateTime.parse(since));
    _ensureSignedIn(userId);
    final skipped = await _transaction.run(() async {
      await _ensureOwner(userId);
      final skipped = await _stored(await _repository.applyPulled(response.changes));
      // After the changes and before the cursor, as the contract says.
      await _applyPurged(response.purged);
      // With the rows, so the cursor never moves past rows not stored.
      await _syncState.write(
        SyncStateKey.lastPulledAt,
        response.serverNow.toUtc().toIso8601String(),
      );
      return skipped;
    });
    _applyDevicesPurged(response.purged);
    _report(skipped);
    // One transaction with the status change: a copy made meanwhile commits
    // after it, so its cleared flag is never overwritten.
    await _transaction.run(() async {
      await _ensureOwner(userId);
      final needsOnboarding = await _catalog.isUntouched();
      _ensureSignedIn(userId);
      // Committed: the phone holds this account's data, even when the push of
      // this run failed. The gate leaves the restore screen. One change, so no
      // reader sees a restored account without its onboarding flag.
      _status.status = _status.status.copyWith(
        restoredUserId: Optional(userId),
        needsOnboarding: needsOnboarding,
      );
    });
  }

  /// Recomputes the due-date caches the stored rows can move, in the same
  /// transaction (a visit pulled from another phone moves its equipment's
  /// next due date), and returns the skipped rows. Saves only what changed.
  /// Equipment whose history a pull skipped is never recomputed here, this
  /// pull or a later one (`SyncStateKey.incompleteEquipment`).
  Future<List<SkippedRow>> _stored(AppliedRows applied) async {
    final stored = await _syncState.read(SyncStateKey.incompleteEquipment);
    final incomplete = {
      if (stored != null) ...(jsonDecode(stored) as List<Object?>).cast<String>(),
    };
    if (!incomplete.containsAll(applied.incompleteEquipmentIds)) {
      incomplete.addAll(applied.incompleteEquipmentIds);
      await _syncState.write(SyncStateKey.incompleteEquipment, jsonEncode(incomplete.toList()));
    }
    await _due.updateEquipment(applied.equipmentIds.difference(incomplete), _now());
    return applied.skipped;
  }

  /// Deletes the rows the server purged, in the caller's transaction
  /// (docs/BACKEND_SCHEMA.md, "What the phone does with `purged`"). A
  /// purged service type that local equipment still points at is recreated
  /// first (the owner's decision, 2026-12-03): the repository leaves it, the
  /// catalogue copies it and moves the equipment, then it goes.
  Future<void> _applyPurged(SyncPurged purged) async {
    if (purged.values.every((ids) => ids.isEmpty)) return;
    await _catalog.recordPurged([...?purged['trades'], ...?purged['service_types']]);
    final applied = await _repository.applyPurged(purged);
    final kept = applied.keptServiceTypes;
    if (kept.isNotEmpty) {
      await _catalog.recreateServiceTypes(kept);
      await _repository.applyPurged({'service_types': kept.toList()});
    }
    // A purged visit the phone still counted moves its equipment's due date.
    await _stored(AppliedRows(skipped: const [], equipmentIds: applied.equipmentIds));
  }

  /// After the commit: this phone's own `devices` row may be among them.
  void _applyDevicesPurged(SyncPurged purged) {
    final ids = purged['devices'];
    if (ids != null && ids.isNotEmpty) unawaited(_devices.applyPurged(ids));
  }

  /// Drops a response that arrives after a sign-out or an account change.
  void _ensureSignedIn(String userId) {
    if (_isDisposed || _session.session?.userId != userId) throw const _SignedOut();
  }

  /// Run first in every transaction that stores the server's answer: a run in
  /// another engine does not see this engine's sign-out, only the wiped phone.
  Future<void> _ensureOwner(String userId) async {
    if (await _syncState.read(SyncStateKey.userId) != userId) throw const _SignedOut();
  }

  /// One log line per skipped row (its table, id and the error's type, never
  /// its values or the error's text) and one error per batch, so a release that
  /// skips rows shows up. A profile's id is the account's, which no report may
  /// hold, so its line names the table only.
  void _report(List<SkippedRow> skipped) {
    if (skipped.isEmpty) return;
    for (final row in skipped) {
      final id = row.table == 'profiles' ? '' : ' ${row.id}';
      _reporting.log('sync skipped ${row.table}$id: ${row.error.runtimeType}');
    }
    unawaited(
      _reporting.recordError(
        skipped.first.error,
        StackTrace.current,
        reason: 'sync skipped ${skipped.length} rows',
      ),
    );
  }

  /// 5 s, 10 s, 20 s … capped; any trigger runs sooner.
  void _retryLater() {
    if (_isDisposed || _session.session == null) return;
    final delay = _firstRetry * math.pow(2, math.min(_failures, 16));
    _failures++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay < _maxRetry ? delay : _maxRetry, () => unawaited(sync()));
  }

  void _cancelTimers() {
    _writeTimer?.cancel();
    _retryTimer?.cancel();
  }
}

/// The account signed in again while its wipe ran.
final class const _Returned() implements Exception;

/// The session ended or changed during the run, or the phone's data did.
final class const _SignedOut() implements Exception;

/// The local rows belong to another account than the session's.
final class const _OtherAccount() implements Exception;
