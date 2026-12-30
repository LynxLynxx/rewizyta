import 'dart:convert';
import 'dart:math' as math;

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';
import 'package:rewizyta_services/src/catalog/catalog_service.dart';
import 'package:rewizyta_services/src/common/clean_text.dart';
import 'package:rewizyta_services/src/common/stamp_after.dart';
import 'package:rewizyta_services/src/due/due_date_updater.dart';
import 'package:rewizyta_services/src/sync/sync_status_observer.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:uuid/uuid.dart';

final class CatalogServiceImpl(
  final TradesRepository _trades,
  final ServiceTypesRepository _serviceTypes,
  final EquipmentRepository _equipment,
  VisitsRepository visits,
  final TransactionRunner _transaction,
  final UserSessionObserver _session,
  final SyncStateRepository _syncState,
  final SyncStatusObserver _status, {
  required String Function(ServiceTypeTemplate template) serviceTypeName,
  DateTime Function()? now,
  Uuid? uuid,
}) implements CatalogService {
  final DueDateUpdater _due = DueDateUpdater(visits, _equipment, _serviceTypes);

  /// The `updated_at` of a new default: older than any edit, so a late copy never replaces one.
  static final _copiedDefaultStamp = DateTime.utc(1970);

  /// The catalogue's name in the product language, from the app's l10n.
  final String Function(ServiceTypeTemplate template) _serviceTypeName = serviceTypeName;
  final DateTime Function() _now = now ?? DateTime.timestamp;
  final Uuid _uuid = uuid ?? const Uuid();

  @override
  Stream<List<Trade>> watchTrades() => _trades.watchAll();

  @override
  Stream<List<ServiceType>> watchServiceTypes() => _serviceTypes.watchAll();

  @override
  Future<void> addTrade(String name) async {
    final cleanName = cleanText(name);
    if (cleanName == null) {
      throw const TradeValidationException(TradeValidationError.nameEmpty);
    }
    final trades = await _trades.watchAll().first;
    final now = _now();
    await _trades.upsert(
      Trade(
        id: _uuid.v4(),
        name: cleanName,
        sortOrder: _after(trades.map((trade) => trade.sortOrder), TradeTemplate.values.length),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> saveServiceType({
    String? id,
    required String tradeId,
    required String name,
    required int cycleMonths,
    int? defaultPriceGrosze,
    bool isArchived = false,
  }) async {
    if (cycleMonths < 1) {
      throw const ServiceTypeValidationException(ServiceTypeValidationError.cycleBelowOne);
    }
    if (cycleMonths > ServiceType.maxCycleMonths) {
      throw const ServiceTypeValidationException(ServiceTypeValidationError.cycleTooLong);
    }
    final cleanName = cleanText(name);
    if (id == null) {
      if (cleanName == null) {
        throw const ServiceTypeValidationException(ServiceTypeValidationError.nameEmpty);
      }
      final types = await _serviceTypes.watchAll().first;
      final now = _now();
      await _serviceTypes.upsert(
        ServiceType(
          id: _uuid.v4(),
          tradeId: tradeId,
          name: cleanName,
          cycleMonths: cycleMonths,
          defaultPriceGrosze: defaultPriceGrosze,
          sortOrder: _after(
            types.map((type) => type.sortOrder),
            ServiceTypeTemplate.values.length,
          ),
          isArchived: isArchived,
          createdAt: now,
          updatedAt: now,
        ),
      );
      return;
    }
    final now = _now();
    await _transaction.run(() async {
      final existing = await _serviceTypes.find(id);
      if (existing == null) {
        throw ServiceTypeNotFoundException(id);
      }
      if (cleanName == null && existing.template == null) {
        throw const ServiceTypeValidationException(ServiceTypeValidationError.nameEmpty);
      }
      // A blank name on a default stores null, so its localized name returns.
      final updated = existing.copyWith(
        name: Optional(cleanName),
        tradeId: Optional(tradeId),
        cycleMonths: cycleMonths,
        defaultPriceGrosze: Optional(defaultPriceGrosze),
        isArchived: isArchived,
      );
      if (updated == existing) {
        return;
      }
      await _serviceTypes.upsert(updated.copyWith(updatedAt: stampAfter(existing.updatedAt, now)));
      if (updated.cycleMonths != existing.cycleMonths) {
        await _due.updateServiceType(updated, now);
      }
    });
  }

  @override
  // One transaction, so a copy cannot commit between the reads.
  Future<bool> isUntouched() => _transaction.run(() async {
    if ((await _serviceTypes.watchAll().first).isNotEmpty) return false;
    // Deleted defaults are the user's choice: copying would bring them back
    // with a newer updated_at, on every phone.
    for (final template in ServiceTypeTemplate.values) {
      if (await _serviceTypes.findByTemplate(template) != null) return false;
    }
    // Purged defaults were deleted ones too, a month ago.
    return (await _purgedDefaults()).isEmpty;
  });

  @override
  Future<void> ensureDefaults() async {
    // Read once, before any await: the session can end or change under the copy.
    final userId = _session.session?.userId;
    if (!await _mayCopyDefaults(userId)) return;
    if (await isUntouched()) {
      await _copy(userId, TradeTemplate.values);
    } else if (_session.session?.userId == userId) {
      // A pull can commit a catalogue before the sync says so; the first-run
      // screen must not be sent back to itself meanwhile.
      _status.status = _status.status.copyWith(needsOnboarding: false);
    }
  }

  @override
  Future<void> copyDefaults(Iterable<TradeTemplate> trades) async {
    final userId = _session.session?.userId;
    if (!await _mayCopyDefaults(userId) || !await _copy(userId, trades)) {
      throw const CatalogNotSyncedException();
    }
  }

  @override
  Future<void> recordPurged(Iterable<String> ids) async {
    final userId = _session.session?.userId;
    if (userId == null) return;
    final defaults = {
      for (final template in <Enum>[...TradeTemplate.values, ...ServiceTypeTemplate.values])
        _uuid.v5(userId, enumToSql(template)),
    };
    final purged = await _purgedDefaults();
    final added = ids.where(defaults.contains).toSet().difference(purged);
    if (added.isEmpty) return;
    await _syncState.write(SyncStateKey.purgedDefaultIds, jsonEncode([...purged, ...added]));
  }

  @override
  Future<void> recreateServiceTypes(Iterable<String> ids) {
    final now = _now();
    return _transaction.run(() async {
      for (final id in ids) {
        final type = await _serviceTypes.find(id);
        if (type == null) continue;
        final copyId = _uuid.v5(id, 'recreated');
        final existing = await _serviceTypes.find(copyId);
        if (existing == null) {
          await _serviceTypes.upsert(
            ServiceType(
              id: copyId,
              // A null template needs a name (a check on both sides).
              name: type.name ?? _serviceTypeName(type.template!),
              cycleMonths: type.cycleMonths,
              tradeId: type.tradeId,
              defaultPriceGrosze: type.defaultPriceGrosze,
              sortOrder: type.sortOrder,
              isArchived: type.isArchived,
              createdAt: type.createdAt,
              updatedAt: now,
            ),
          );
        } else if (existing.isDeleted) {
          await _serviceTypes.upsert(
            existing.copyWith(
              updatedAt: stampAfter(existing.updatedAt, now),
              deletedAt: const Optional.empty(),
            ),
          );
        }
        final moved = await _equipment.findByServiceType(id, includeDeleted: true);
        for (final equipment in moved) {
          await _equipment.upsert(
            equipment.copyWith(
              serviceTypeId: copyId,
              updatedAt: stampAfter(equipment.updatedAt, now),
            ),
          );
        }
        // Only a reused copy with another cycle moves the due dates.
        if (existing != null && existing.cycleMonths != type.cycleMonths) {
          await _due.updateEquipment(moved.map((equipment) => equipment.id), now);
        }
      }
    });
  }

  /// The sort order after [sortOrders] and after the first [defaults] slots,
  /// which [copyDefaults] fills by template index, so defaults restored later
  /// still come first. A template added in a later release can tie with the
  /// first custom row (then the older row wins).
  static int _after(Iterable<int> sortOrders, int defaults) =>
      sortOrders.fold(defaults - 1, math.max) + 1;

  /// Copies [trades] with the ids of [userId], the user who asked. False, with
  /// nothing written, when the session is no longer theirs.
  Future<bool> _copy(String? userId, Iterable<TradeTemplate> trades) async {
    final picked = trades.toSet();
    final now = _now();
    final copied = await _transaction.run(() async {
      // Inside the transaction: an account switch wipes the database in one of its own.
      if (_session.session?.userId != userId) return false;
      // Catalogue order, not pick order, so sort_order is stable.
      for (final template in TradeTemplate.values.where(picked.contains)) {
        final trade = await _copyTrade(userId, template, now);
        for (final typeTemplate in template.serviceTypes) {
          await _copyServiceType(userId, typeTemplate, trade.id, now);
        }
      }
      return true;
    });
    if (copied) _status.status = _status.status.copyWith(needsOnboarding: false);
    return copied;
  }

  /// Signed in, only after the first pull: before it the phone does not know
  /// what the account holds, so a copy could add trades it never picked.
  Future<bool> _mayCopyDefaults(String? userId) async =>
      userId == null || await _syncState.read(SyncStateKey.lastPulledAt) != null;

  /// A copied default's id: UUID v5 of its `template_key` in the user's id,
  /// so two phones that seed one account make the same rows and converge
  /// under last-write-wins (docs/BACKEND_SCHEMA.md, "Ids of default-catalogue
  /// rows"). Random without a session (a build with no backend), and for a
  /// default the server purged: its v5 id stays tombstoned.
  Future<String> _defaultId(String? userId, Enum template) async {
    if (userId == null) return _uuid.v4();
    final id = _uuid.v5(userId, enumToSql(template));
    return (await _purgedDefaults()).contains(id) ? _uuid.v4() : id;
  }

  Future<Set<String>> _purgedDefaults() async {
    final stored = await _syncState.read(SyncStateKey.purgedDefaultIds);
    return {if (stored != null) ...(jsonDecode(stored) as List<Object?>).cast<String>()};
  }

  Future<Trade> _copyTrade(String? userId, TradeTemplate template, DateTime now) async {
    final existing = await _trades.findByTemplate(template);
    if (existing != null && !existing.isDeleted) {
      return existing;
    }
    final trade =
        existing?.copyWith(
          updatedAt: stampAfter(existing.updatedAt, now),
          deletedAt: const Optional.empty(),
        ) ??
        Trade(
          id: await _defaultId(userId, template),
          template: template,
          sortOrder: template.index,
          createdAt: now,
          updatedAt: _copiedDefaultStamp,
        );
    await _trades.upsert(trade);
    return trade;
  }

  Future<void> _copyServiceType(
    String? userId,
    ServiceTypeTemplate template,
    String tradeId,
    DateTime now,
  ) async {
    final existing = await _serviceTypes.findByTemplate(template);
    if (existing == null) {
      await _serviceTypes.upsert(
        ServiceType(
          id: await _defaultId(userId, template),
          tradeId: tradeId,
          cycleMonths: template.cycleMonths,
          template: template,
          // Across the catalogue, not per trade: pickers list the types of all
          // trades together, and a tie would fall to the random id.
          sortOrder: template.index,
          createdAt: now,
          updatedAt: _copiedDefaultStamp,
        ),
      );
    } else if (existing.isDeleted) {
      // A restored type stays under its own trade while that one is live; a
      // purged trade (trade_id null) or a deleted one sends it back under [tradeId].
      final current = switch (existing.tradeId) {
        final id? => await _trades.find(id),
        null => null,
      };
      await _serviceTypes.upsert(
        existing.copyWith(
          tradeId: Optional(current != null && !current.isDeleted ? current.id : tradeId),
          updatedAt: stampAfter(existing.updatedAt, now),
          deletedAt: const Optional.empty(),
        ),
      );
    }
  }
}
