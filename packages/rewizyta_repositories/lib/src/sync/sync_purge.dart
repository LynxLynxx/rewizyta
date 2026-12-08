import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:rewizyta_repositories/src/catalog/dto/service_type_dto.dart';
import 'package:rewizyta_repositories/src/catalog/service_type_row_mapping.dart';
import 'package:rewizyta_repositories/src/database/app_database.dart';
import 'package:rewizyta_repositories/src/database/outbox_writer.dart';
import 'package:rewizyta_repositories/src/reminder/dto/reminder_dto.dart';
import 'package:rewizyta_repositories/src/reminder/reminder_row_mapping.dart';
import 'package:rewizyta_repositories/src/sync/sync_queries.dart';
import 'package:rewizyta_repositories/src/sync/sync_repository.dart';
import 'package:rewizyta_repositories/src/sync/synced_table.dart';
import 'package:rewizyta_repositories/src/visit/dto/visit_dto.dart';
import 'package:rewizyta_repositories/src/visit/visit_row_mapping.dart';

/// Hard-deletes the rows the server purged.
final class SyncPurge(final AppDatabase _db, final SyncedTables _tables) {
  /// [SyncRepository.applyPurged].
  Future<PurgedRows> apply(SyncPurged purged) => _db.transaction(() async {
    // Read first: the cascade takes the items that name the equipment.
    final touched = {
      ...await selectIn(
        _db,
        'SELECT equipment_id AS e FROM visit_items WHERE id',
        purged['visit_items'] ?? const [],
      ),
      ...await selectIn(
        _db,
        'SELECT equipment_id AS e FROM visit_items WHERE visit_id',
        purged['visits'] ?? const [],
      ),
    };
    final kept = <String>{};
    var deleted = 0;
    for (final table in _purgeOrder) {
      for (final chunk in chunked(purged[table] ?? const [])) {
        if (table == 'service_types') {
          kept.addAll(
            await selectIn(
              _db,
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
      equipmentIds: await selectIn(_db, 'SELECT id AS e FROM equipment WHERE id', touched.toList()),
    );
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
}
