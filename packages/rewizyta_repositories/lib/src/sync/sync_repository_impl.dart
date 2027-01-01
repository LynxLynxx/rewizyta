import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';
import 'package:rewizyta_repositories/src/database/converters.dart';
import 'package:rewizyta_repositories/src/settings/app_settings_repository.dart';
import 'package:rewizyta_repositories/src/sync/sync_apply.dart';
import 'package:rewizyta_repositories/src/sync/sync_purge.dart';
import 'package:rewizyta_repositories/src/sync/sync_repository.dart';
import 'package:rewizyta_repositories/src/sync/sync_state_repository.dart';
import 'package:rewizyta_repositories/src/sync/synced_table.dart';

final class SyncRepositoryImpl(final AppDatabase _db) implements SyncRepository {
  late final _tables = syncedTables(_db);
  late final _apply = SyncApply(_db, _tables);
  late final _purge = SyncPurge(_db, _tables);

  @override
  Future<List<OutboxEntry>> pending({required int limit, OutboxEntry? after}) async {
    final outbox = _db.outbox;
    final rank = CaseWhenExpression(
      cases: [
        for (final (index, table) in SyncRepository.tables.indexed)
          CaseWhen(outbox.entity.equals(table), then: Constant(index)),
      ],
      orElse: Constant(SyncRepository.tables.length),
    );
    final query = _db.select(outbox)
      ..orderBy([(_) => OrderingTerm.asc(rank), (o) => OrderingTerm.asc(o.id)])
      ..limit(limit);
    if (after != null) {
      final afterRank = _rank(after.entity);
      query.where(
        (o) =>
            rank.isBiggerThanValue(afterRank) |
            (rank.equals(afterRank) & o.id.isBiggerThanValue(after.id)),
      );
    }
    final rows = await query.get();
    return [
      for (final row in rows)
        OutboxEntry(
          id: row.id,
          entity: row.entity,
          entityId: row.entityId,
          payload: jsonDecode(row.payload) as Map<String, dynamic>,
        ),
    ];
  }

  @override
  Future<void> acknowledge(Iterable<int> ids) async {
    if (ids.isEmpty) return;
    await (_db.delete(_db.outbox)..where((o) => o.id.isIn(ids))).go();
  }

  @override
  Future<void> recordFailures(Map<int, String> errors) => _db.transaction(() async {
    for (final MapEntry(key: id, value: error) in errors.entries) {
      // SQLite reads the old row on the right-hand side, so the case sees the
      // previous answer.
      await (_db.update(_db.outbox)..where((o) => o.id.equals(id))).write(
        OutboxCompanion.custom(
          attempts: error.startsWith(_waitsForParent)
              ? const Constant(0)
              : CaseWhenExpression(
                  cases: [CaseWhen(_isRefusal, then: _db.outbox.attempts + const Constant(1))],
                  orElse: const Constant(1),
                ),
          lastError: Variable(error),
        ),
      );
    }
  });

  @override
  Stream<({int count, int? lastId, bool hasRefused})> watchOutbox() {
    final count = _db.outbox.id.count();
    final lastId = _db.outbox.id.max();
    final refused = _db.outbox.id.count(
      filter: _db.outbox.attempts.isBiggerOrEqualValue(2) & _isRefusal,
    );
    final query = _db.selectOnly(_db.outbox)..addColumns([count, lastId, refused]);
    return query.watchSingle().map(
      (row) =>
          (count: row.read(count)!, lastId: row.read(lastId), hasRefused: row.read(refused)! > 0),
    );
  }

  @override
  Future<AppliedRows> applyPulled(SyncChanges changes) => _apply.apply(changes, serverWins: false);

  @override
  Future<AppliedRows> applyStale(SyncChanges changes) => _apply.apply(changes, serverWins: true);

  @override
  Future<void> wipe() => _db.transaction(() async {
    // Children first, so no cascade or deferred key has anything left to do.
    for (final table in SyncRepository.tables.reversed) {
      await _db.delete(_tables[table]!.info).go();
    }
    // DELETE keeps sqlite_sequence, so new outbox ids stay above the ones
    // SyncService has seen and a write still starts a run.
    await _db.delete(_db.outbox).go();
    // The device id stays: the `devices` row id is v5 of it in the user's id,
    // so it is per account anyway, and an account that returns gets its own
    // row back instead of a second one with the same token.
    await (_db.delete(
      _db.syncState,
    )..where((s) => s.key.isNotValue(enumToSql(SyncStateKey.deviceId)))).go();
    await (_db.delete(_db.appSettings)..where(
          (s) => s.key.isIn([for (final key in AppSettingKey.accountScoped) enumToSql(key)]),
        ))
        .go();
  });

  @override
  Future<PurgedRows> applyPurged(SyncPurged purged) => _purge.apply(purged);

  /// The kept message is the server's refusal of the row, not a 23503 and not
  /// the failure name an older build kept for a push with no answer.
  Expression<bool> get _isRefusal =>
      _db.outbox.lastError.like('_____: %') & _db.outbox.lastError.like('$_waitsForParent%').not();

  static const _waitsForParent = '23503:';

  static int _rank(String entity) {
    final index = SyncRepository.tables.indexOf(entity);
    return index < 0 ? SyncRepository.tables.length : index;
  }
}
