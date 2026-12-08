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
import 'package:rewizyta_repositories/src/device/device_row_mapping.dart';
import 'package:rewizyta_repositories/src/device/dto/device_dto.dart';
import 'package:rewizyta_repositories/src/equipment/dto/equipment_dto.dart';
import 'package:rewizyta_repositories/src/equipment/equipment_row_mapping.dart';
import 'package:rewizyta_repositories/src/profile/dto/profile_dto.dart';
import 'package:rewizyta_repositories/src/profile/profile_row_mapping.dart';
import 'package:rewizyta_repositories/src/reminder/dto/reminder_dto.dart';
import 'package:rewizyta_repositories/src/reminder/reminder_row_mapping.dart';
import 'package:rewizyta_repositories/src/sync/sync_queries.dart';
import 'package:rewizyta_repositories/src/sync/sync_repository.dart';
import 'package:rewizyta_repositories/src/visit/dto/visit_dto.dart';
import 'package:rewizyta_repositories/src/visit/dto/visit_item_dto.dart';
import 'package:rewizyta_repositories/src/visit/visit_item_row_mapping.dart';
import 'package:rewizyta_repositories/src/visit/visit_row_mapping.dart';

typedef SyncedTables = Map<String, SyncedTable<Table, Object?>>;

typedef DecodedRow<D> = ({String key, DateTime updatedAt, Insertable<D> row});

/// One synced table as the apply sees it.
final class SyncedTable<T extends Table, D>(
  final TableInfo<T, D> info,
  final String key,
  final DecodedRow<D> Function(Map<String, dynamic> json) decode,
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
    final decoded = <DecodedRow<D>>[];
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
    for (final chunk in chunked(keys)) {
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
    for (final chunk in chunked(keys)) {
      final query = db.select(db.outbox)
        ..where((o) => o.entity.equals(table) & o.entityId.isIn(chunk));
      result.addAll((await query.get()).map((entry) => entry.entityId));
    }
    return result;
  }
}

/// Each synced table with its key column and its decode: JSON → DTO →
/// domain model → the shared companion mapping, `user_id` from the DTO.
SyncedTables syncedTables(AppDatabase db) => {
  'profiles': SyncedTable(db.profiles, 'user_id', (json) {
    final profile = ProfileDto.fromJson(json).toDomain();
    return (key: profile.userId, updatedAt: profile.updatedAt, row: profile.toCompanion());
  }),
  'trades': SyncedTable(db.trades, 'id', (json) {
    final dto = TradeDto.fromJson(json);
    final trade = dto.toDomain();
    return (
      key: trade.id,
      updatedAt: trade.updatedAt,
      row: trade.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'service_types': SyncedTable(db.serviceTypes, 'id', (json) {
    final dto = ServiceTypeDto.fromJson(json);
    final type = dto.toDomain();
    return (
      key: type.id,
      updatedAt: type.updatedAt,
      row: type.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'clients': SyncedTable(db.clients, 'id', (json) {
    final dto = ClientDto.fromJson(json);
    final client = dto.toDomain();
    return (
      key: client.id,
      updatedAt: client.updatedAt,
      row: client.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'equipment': SyncedTable(db.equipmentTable, 'id', (json) {
    final dto = EquipmentDto.fromJson(json);
    final equipment = dto.toDomain();
    return (
      key: equipment.id,
      updatedAt: equipment.updatedAt,
      row: equipment.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'appointments': SyncedTable(db.appointments, 'id', (json) {
    final dto = AppointmentDto.fromJson(json);
    final appointment = dto.toDomain();
    return (
      key: appointment.id,
      updatedAt: appointment.updatedAt,
      row: appointment.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'visits': SyncedTable(db.visits, 'id', (json) {
    final dto = VisitDto.fromJson(json);
    final visit = dto.toDomain();
    return (
      key: visit.id,
      updatedAt: visit.updatedAt,
      row: visit.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'visit_items': SyncedTable(db.visitItems, 'id', (json) {
    final dto = VisitItemDto.fromJson(json);
    final item = dto.toDomain();
    return (
      key: item.id,
      updatedAt: item.updatedAt,
      row: item.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'devices': SyncedTable(db.devices, 'id', (json) {
    final dto = DeviceDto.fromJson(json);
    final device = dto.toDomain();
    return (
      key: device.id,
      updatedAt: device.updatedAt,
      row: device.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
  'reminders': SyncedTable(db.reminders, 'id', (json) {
    final dto = ReminderDto.fromJson(json);
    final reminder = dto.toDomain();
    return (
      key: reminder.id,
      updatedAt: reminder.updatedAt,
      row: reminder.toCompanion().copyWith(userId: Value(dto.userId)),
    );
  }),
};
