import 'package:drift/drift.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';
import 'package:rewizyta_repositories/src/sync/sync_queries.dart';
import 'package:rewizyta_repositories/src/sync/sync_repository.dart';
import 'package:rewizyta_repositories/src/sync/synced_table.dart';

/// Stores the rows the server sent.
final class SyncApply(final AppDatabase _db, final SyncedTables _tables) {
  /// Applies [changes] in one transaction (a savepoint inside a caller's). A
  /// row whose parent the sync skipped would fail the deferred foreign keys
  /// at commit and with them the whole pull, so the apply checks the keys
  /// before committing and replays without the orphans. A replay rather than
  /// a delete: an orphan may be an update of a row the phone already holds,
  /// which then stays as it was.
  Future<AppliedRows> apply(SyncChanges changes, {required bool serverWins}) async {
    final orphans = <(String, String)>{};
    while (true) {
      try {
        return await _db.transaction(
          () => _applyOnce(changes, serverWins: serverWins, orphans: orphans),
        );
      } on _OrphansFound catch (found) {
        // Each round leaves out at least one more written row, so it ends.
        orphans.addAll(found.rows);
      }
    }
  }

  Future<AppliedRows> _applyOnce(
    SyncChanges changes, {
    required bool serverWins,
    required Set<(String, String)> orphans,
  }) async {
    final skipped = <SkippedRow>[];
    final written = <(String, String)>{};
    for (final MapEntry(key: table, value: rows) in changes.entries) {
      if (_tables.containsKey(table)) continue;
      for (final row in rows) {
        final id = row['id'];
        skipped.add(
          SkippedRow(
            table: table,
            id: id is String ? id : null,
            error: SyncRowSkippedException(table, SyncRowSkip.unknownTable),
          ),
        );
      }
    }
    for (final table in SyncRepository.tables) {
      final rows = changes[table];
      if (rows == null || rows.isEmpty) continue;
      skipped.addAll(
        await _tables[table]!.apply(
          _db,
          table,
          rows,
          serverWins: serverWins,
          orphans: orphans,
          written: written,
        ),
      );
    }
    final found = <(String, String)>{};
    for (final table in {for (final (table, _) in written) table}) {
      final violations = await _db.customSelect('PRAGMA foreign_key_check($table)').get();
      for (final violation in violations) {
        final key = await _keyOfRow(table, violation.read<int>('rowid'));
        if (key != null && written.contains((table, key))) found.add((table, key));
      }
    }
    if (found.isNotEmpty) throw _OrphansFound(found);
    final incomplete = await _equipmentOfSkippedVisits(changes, skipped);
    return AppliedRows(
      skipped: skipped,
      equipmentIds: (await _equipmentOf(written)).difference(incomplete),
      incompleteEquipmentIds: incomplete,
    );
  }

  /// The equipment whose due-date caches the written rows can move: written
  /// equipment, the equipment of written visit items, of the items of
  /// written visits and of written service types.
  Future<Set<String>> _equipmentOf(Set<(String, String)> written) async {
    List<String> keysOf(String table) => [
      for (final (t, key) in written)
        if (t == table) key,
    ];
    return {
      ...keysOf('equipment'),
      ...await selectIn(
        _db,
        'SELECT equipment_id AS e FROM visit_items WHERE id',
        keysOf('visit_items'),
      ),
      ...await selectIn(
        _db,
        'SELECT equipment_id AS e FROM visit_items WHERE visit_id',
        keysOf('visits'),
      ),
      ...await selectIn(
        _db,
        'SELECT id AS e FROM equipment WHERE service_type_id',
        keysOf('service_types'),
      ),
    };
  }

  /// The equipment of skipped visits and visit items. The phone lacks part of
  /// their history, so a recompute would go back to an older due date and
  /// push it over the cache another phone built from all of it; their caches
  /// stay as pulled.
  Future<Set<String>> _equipmentOfSkippedVisits(
    SyncChanges changes,
    List<SkippedRow> skipped,
  ) async {
    final items = {
      for (final row in skipped)
        if (row.table == 'visit_items') row.id,
    };
    final visits = [
      for (final row in skipped)
        if (row.table == 'visits' && row.id != null) row.id!,
    ];
    return {
      // A skipped item without a readable id matches the null in [items].
      for (final json in changes['visit_items'] ?? const <Map<String, dynamic>>[])
        if (json['equipment_id'] case final String equipmentId when items.contains(json['id']))
          equipmentId,
      ...await selectIn(_db, 'SELECT equipment_id AS e FROM visit_items WHERE visit_id', visits),
    };
  }

  Future<String?> _keyOfRow(String table, int rowid) async {
    final key = _tables[table]!.key;
    final row = await _db
        .customSelect('SELECT $key AS k FROM $table WHERE rowid = ?', variables: [Variable(rowid)])
        .getSingleOrNull();
    return row?.read<String>('k');
  }
}

/// Rows the apply wrote whose parent is missing; caught by [SyncApply.apply], which
/// rolls the round back and replays without them.
final class const _OrphansFound(final Set<(String, String)> rows) implements Exception;
