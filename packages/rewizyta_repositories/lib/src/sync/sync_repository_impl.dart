import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/src/appointment/appointment_row_mapping.dart';
import 'package:rewizyta_repositories/src/appointment/dto/appointment_dto.dart';
import 'package:rewizyta_repositories/src/catalog/dto/service_type_dto.dart';
import 'package:rewizyta_repositories/src/catalog/dto/trade_dto.dart';
import 'package:rewizyta_repositories/src/catalog/service_type_row_mapping.dart';
import 'package:rewizyta_repositories/src/catalog/trade_row_mapping.dart';
import 'package:rewizyta_repositories/src/client/client_row_mapping.dart';
import 'package:rewizyta_repositories/src/client/dto/client_dto.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';
import 'package:rewizyta_repositories/src/database/converters.dart';
import 'package:rewizyta_repositories/src/database/outbox_writer.dart';
import 'package:rewizyta_repositories/src/device/device_row_mapping.dart';
import 'package:rewizyta_repositories/src/device/dto/device_dto.dart';
import 'package:rewizyta_repositories/src/equipment/dto/equipment_dto.dart';
import 'package:rewizyta_repositories/src/equipment/equipment_row_mapping.dart';
import 'package:rewizyta_repositories/src/profile/dto/profile_dto.dart';
import 'package:rewizyta_repositories/src/profile/profile_row_mapping.dart';
import 'package:rewizyta_repositories/src/reminder/dto/reminder_dto.dart';
import 'package:rewizyta_repositories/src/reminder/reminder_row_mapping.dart';
import 'package:rewizyta_repositories/src/settings/app_settings_repository.dart';
import 'package:rewizyta_repositories/src/sync/sync_repository.dart';
import 'package:rewizyta_repositories/src/visit/dto/visit_dto.dart';
import 'package:rewizyta_repositories/src/visit/dto/visit_item_dto.dart';
import 'package:rewizyta_repositories/src/visit/visit_item_row_mapping.dart';
import 'package:rewizyta_repositories/src/visit/visit_row_mapping.dart';

final class SyncRepositoryImpl(final AppDatabase _db) implements SyncRepository {
  /// Each synced table with its key column and its decode: JSON → DTO →
  /// domain model → the shared companion mapping, `user_id` from the DTO.
  late final Map<String, _SyncedTable<Table, Object?>> _tables = {
    'profiles': _SyncedTable(_db.profiles, 'user_id', (json) {
      final profile = ProfileDto.fromJson(json).toDomain();
      return (key: profile.userId, updatedAt: profile.updatedAt, row: profile.toCompanion());
    }),
    'trades': _SyncedTable(_db.trades, 'id', (json) {
      final dto = TradeDto.fromJson(json);
      final trade = dto.toDomain();
      return (
        key: trade.id,
        updatedAt: trade.updatedAt,
        row: trade.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'service_types': _SyncedTable(_db.serviceTypes, 'id', (json) {
      final dto = ServiceTypeDto.fromJson(json);
      final type = dto.toDomain();
      return (
        key: type.id,
        updatedAt: type.updatedAt,
        row: type.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'clients': _SyncedTable(_db.clients, 'id', (json) {
      final dto = ClientDto.fromJson(json);
      final client = dto.toDomain();
      return (
        key: client.id,
        updatedAt: client.updatedAt,
        row: client.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'equipment': _SyncedTable(_db.equipmentTable, 'id', (json) {
      final dto = EquipmentDto.fromJson(json);
      final equipment = dto.toDomain();
      return (
        key: equipment.id,
        updatedAt: equipment.updatedAt,
        row: equipment.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'appointments': _SyncedTable(_db.appointments, 'id', (json) {
      final dto = AppointmentDto.fromJson(json);
      final appointment = dto.toDomain();
      return (
        key: appointment.id,
        updatedAt: appointment.updatedAt,
        row: appointment.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'visits': _SyncedTable(_db.visits, 'id', (json) {
      final dto = VisitDto.fromJson(json);
      final visit = dto.toDomain();
      return (
        key: visit.id,
        updatedAt: visit.updatedAt,
        row: visit.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'visit_items': _SyncedTable(_db.visitItems, 'id', (json) {
      final dto = VisitItemDto.fromJson(json);
      final item = dto.toDomain();
      return (
        key: item.id,
        updatedAt: item.updatedAt,
        row: item.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'devices': _SyncedTable(_db.devices, 'id', (json) {
      final dto = DeviceDto.fromJson(json);
      final device = dto.toDomain();
      return (
        key: device.id,
        updatedAt: device.updatedAt,
        row: device.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
    'reminders': _SyncedTable(_db.reminders, 'id', (json) {
      final dto = ReminderDto.fromJson(json);
      final reminder = dto.toDomain();
      return (
        key: reminder.id,
        updatedAt: reminder.updatedAt,
        row: reminder.toCompanion().copyWith(userId: Value(dto.userId)),
      );
    }),
  };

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
      await (_db.update(_db.outbox)..where((o) => o.id.equals(id))).write(
        OutboxCompanion.custom(
          attempts: _db.outbox.attempts + const Constant(1),
          lastError: Variable(error),
        ),
      );
    }
  });

  @override
  Stream<({int count, int? lastId})> watchOutbox() {
    final count = _db.outbox.id.count();
    final lastId = _db.outbox.id.max();
    final query = _db.selectOnly(_db.outbox)..addColumns([count, lastId]);
    return query.watchSingle().map((row) => (count: row.read(count)!, lastId: row.read(lastId)));
  }

  @override
  Future<AppliedRows> applyPulled(SyncChanges changes) => _apply(changes, serverWins: false);

  @override
  Future<AppliedRows> applyStale(SyncChanges changes) => _apply(changes, serverWins: true);

  @override
  Future<void> wipe() => _db.transaction(() async {
    // Children first, so no cascade or deferred key has anything left to do.
    for (final table in SyncRepository.tables.reversed) {
      await _db.delete(_tables[table]!.info).go();
    }
    // DELETE keeps sqlite_sequence, so new outbox ids stay above the ones
    // SyncService has seen and a write still starts a run.
    await _db.delete(_db.outbox).go();
    await _db.delete(_db.syncState).go();
    await (_db.delete(_db.appSettings)..where(
          (s) => s.key.isIn([for (final key in AppSettingKey.accountScoped) enumToSql(key)]),
        ))
        .go();
  });

  @override
  Future<PurgedRows> applyPurged(SyncPurged purged) => _db.transaction(() async {
    // Read first: the cascade takes the items that name the equipment.
    final touched = {
      ...await _select(
        'SELECT equipment_id AS e FROM visit_items WHERE id',
        purged['visit_items'] ?? const [],
      ),
      ...await _select(
        'SELECT equipment_id AS e FROM visit_items WHERE visit_id',
        purged['visits'] ?? const [],
      ),
    };
    final kept = <String>{};
    var deleted = 0;
    for (final table in _purgeOrder) {
      for (final chunk in _chunked(purged[table] ?? const [])) {
        if (table == 'service_types') {
          kept.addAll(
            await _select(
              'SELECT service_type_id AS e FROM equipment WHERE service_type_id',
              chunk,
            ),
          );
        }
        deleted += await _db.customUpdate(
          'DELETE FROM $table WHERE id IN (${List.filled(chunk.length, '?').join(', ')})'
          '${_unused(table)}',
          variables: [for (final id in chunk) Variable(id)],
          updates: _syncedTables,
          updateKind: UpdateKind.delete,
        );
      }
    }
    if (deleted > 0) await _settleOutbox();
    return PurgedRows(
      keptServiceTypes: kept,
      equipmentIds: await _select('SELECT id AS e FROM equipment WHERE id', touched.toList()),
    );
  });

  @override
  Future<bool> purgeDeleted(DateTime before) => _db.transaction(() async {
    if ((await pending(limit: 1)).isNotEmpty) return false;
    for (final table in _purgeOrder) {
      await _db.customUpdate(
        'DELETE FROM $table WHERE deleted_at < ?${_unused(table)}',
        variables: [Variable(before)],
        updates: _syncedTables,
        updateKind: UpdateKind.delete,
      );
    }
    return true;
  });

  /// The server's order in `purge_deleted()`: each table sees the cascades of
  /// the ones before, so a service type whose last equipment goes with a
  /// client is free by the time its turn comes.
  static const _purgeOrder = [
    'clients',
    'equipment',
    'appointments',
    'visits',
    'visit_items',
    'reminders',
    'devices',
    'service_types',
    'trades',
  ];

  /// `equipment.service_type_id` has no delete action, so a service type in
  /// use would fail the deferred key at commit.
  static String _unused(String table) => table == 'service_types'
      ? ' AND NOT EXISTS (SELECT 1 FROM equipment WHERE service_type_id = service_types.id)'
      : '';

  late final Set<TableInfo<Table, Object?>> _syncedTables = {
    for (final table in _tables.values) table.info,
  };

  /// After a purge: drops the entries of rows that are gone (cascaded
  /// children and writes made during a push included), then writes again
  /// each pending entry whose link a foreign key cleared.
  Future<void> _settleOutbox() async {
    for (final table in _purgeOrder) {
      await _db.customUpdate(
        'DELETE FROM outbox WHERE entity = ? AND entity_id NOT IN (SELECT id FROM $table)',
        variables: [Variable(table)],
        updates: {_db.outbox},
        updateKind: UpdateKind.delete,
      );
    }
    final entries = await (_db.select(
      _db.outbox,
    )..where((o) => o.entity.isIn(['visits', 'reminders', 'service_types']))).get();
    for (final entry in entries) {
      final payload = jsonDecode(entry.payload) as Map<String, dynamic>;
      bool cleared(String key, String? link) => payload[key] != null && link == null;
      final id = entry.entityId;
      switch (entry.entity) {
        case 'visits':
          final row = await (_db.select(_db.visits)..where((v) => v.id.equals(id))).getSingle();
          if (!cleared('appointment_id', row.appointmentId)) continue;
          final visit = row.toDomain();
          await _db.upsertSynced(
            _db.visits,
            row,
            id: id,
            isDeleted: visit.isDeleted,
            payload: VisitDto.fromDomain(visit).toJson(),
          );
        case 'reminders':
          final row = await (_db.select(_db.reminders)..where((r) => r.id.equals(id))).getSingle();
          if (!cleared('equipment_id', row.equipmentId) &&
              !cleared('appointment_id', row.appointmentId)) {
            continue;
          }
          final reminder = row.toDomain();
          await _db.upsertSynced(
            _db.reminders,
            row,
            id: id,
            isDeleted: reminder.isDeleted,
            payload: ReminderDto.fromDomain(reminder).toJson(),
          );
        case 'service_types':
          final row = await (_db.select(
            _db.serviceTypes,
          )..where((s) => s.id.equals(id))).getSingle();
          if (!cleared('trade_id', row.tradeId)) continue;
          final type = row.toDomain();
          await _db.upsertSynced(
            _db.serviceTypes,
            row,
            id: id,
            isDeleted: type.isDeleted,
            payload: ServiceTypeDto.fromDomain(type).toJson(),
          );
      }
    }
  }

  static int _rank(String entity) {
    final index = SyncRepository.tables.indexOf(entity);
    return index < 0 ? SyncRepository.tables.length : index;
  }

  /// Applies [changes] in one transaction (a savepoint inside a caller's). A
  /// row whose parent the sync skipped would fail the deferred foreign keys
  /// at commit and with them the whole pull, so the apply checks the keys
  /// before committing and replays without the orphans. A replay rather than
  /// a delete: an orphan may be an update of a row the phone already holds,
  /// which then stays as it was.
  Future<AppliedRows> _apply(SyncChanges changes, {required bool serverWins}) async {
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
      ...await _select('SELECT equipment_id AS e FROM visit_items WHERE id', keysOf('visit_items')),
      ...await _select(
        'SELECT equipment_id AS e FROM visit_items WHERE visit_id',
        keysOf('visits'),
      ),
      ...await _select(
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
      ...await _select('SELECT equipment_id AS e FROM visit_items WHERE visit_id', visits),
    };
  }

  /// The `e` column of [query] `IN` [keys], a chunk at a time.
  Future<Set<String>> _select(String query, List<String> keys) async {
    final result = <String>{};
    for (final chunk in _chunked(keys)) {
      final rows = await _db
          .customSelect(
            '$query IN (${List.filled(chunk.length, '?').join(', ')})',
            variables: [for (final key in chunk) Variable(key)],
          )
          .get();
      result.addAll(rows.map((row) => row.read<String>('e')));
    }
    return result;
  }

  Future<String?> _keyOfRow(String table, int rowid) async {
    final key = _tables[table]!.key;
    final row = await _db
        .customSelect('SELECT $key AS k FROM $table WHERE rowid = ?', variables: [Variable(rowid)])
        .getSingleOrNull();
    return row?.read<String>('k');
  }
}

typedef _Decoded<D> = ({String key, DateTime updatedAt, Insertable<D> row});

/// One synced table as the apply sees it.
final class _SyncedTable<T extends Table, D>(
  final TableInfo<T, D> info,
  final String key,
  final _Decoded<D> Function(Map<String, dynamic> json) decode,
) {
  Future<List<SkippedRow>> apply(
    AppDatabase db,
    String table,
    List<Map<String, dynamic>> rows, {
    required bool serverWins,
    required Set<(String, String)> orphans,
    required Set<(String, String)> written,
  }) async {
    final skipped = <SkippedRow>[];
    final decoded = <_Decoded<D>>[];
    for (final json in rows) {
      try {
        final row = decode(json);
        if (orphans.contains((table, row.key))) {
          skipped.add(
            SkippedRow(
              table: table,
              id: row.key,
              error: SyncRowSkippedException(table, SyncRowSkip.missingParent),
            ),
          );
        } else {
          decoded.add(row);
        }
        // A cast in a generated fromJson throws a TypeError, not an Exception.
      } on Object catch (error) {
        final id = json[key];
        skipped.add(SkippedRow(table: table, id: id is String ? id : null, error: error));
      }
    }
    final keys = [for (final row in decoded) row.key];
    final local = serverWins ? const <String, DateTime>{} : await _localUpdatedAt(db, keys);
    final pending = serverWins ? await _pendingKeys(db, table, keys) : const <String>{};
    for (final row in decoded) {
      final localUpdatedAt = local[row.key];
      if (localUpdatedAt != null && !row.updatedAt.isAfter(localUpdatedAt)) continue;
      if (pending.contains(row.key)) continue;
      try {
        // An upsert, never insert-or-replace: a replace deletes the row
        // first, and the cascade would take its children with it.
        await db.into(info).insertOnConflictUpdate(row.row);
        written.add((table, row.key));
      } on Exception {
        // A local constraint, e.g. the unique template_key of a default the
        // phone copied with another id.
        skipped.add(
          SkippedRow(
            table: table,
            id: row.key,
            error: SyncRowSkippedException(table, SyncRowSkip.localConflict),
          ),
        );
      }
    }
    return skipped;
  }

  /// `updated_at` of the local rows, read as instants: the stored text has 3
  /// or 6 fractional digits, so comparing it as text would misorder them.
  Future<Map<String, DateTime>> _localUpdatedAt(AppDatabase db, List<String> keys) async {
    final result = <String, DateTime>{};
    for (final chunk in _chunked(keys)) {
      final rows = await db
          .customSelect(
            'SELECT $key AS k, updated_at AS u FROM ${info.actualTableName} '
            'WHERE $key IN (${List.filled(chunk.length, '?').join(', ')})',
            variables: [for (final k in chunk) Variable(k)],
          )
          .get();
      for (final row in rows) {
        result[row.read<String>('k')] = DateTime.parse(row.read<String>('u'));
      }
    }
    return result;
  }

  Future<Set<String>> _pendingKeys(AppDatabase db, String table, List<String> keys) async {
    final result = <String>{};
    for (final chunk in _chunked(keys)) {
      final query = db.select(db.outbox)
        ..where((o) => o.entity.equals(table) & o.entityId.isIn(chunk));
      result.addAll((await query.get()).map((entry) => entry.entityId));
    }
    return result;
  }
}

/// [keys] in runs of 500, one `IN (…)` lookup each, well under SQLite's
/// variable limit.
Iterable<List<String>> _chunked(List<String> keys) sync* {
  for (var start = 0; start < keys.length; start += 500) {
    yield keys.sublist(start, (start + 500).clamp(0, keys.length));
  }
}

/// Rows the apply wrote whose parent is missing; caught by `_apply`, which
/// rolls the round back and replays without them.
final class const _OrphansFound(final Set<(String, String)> rows) implements Exception;
