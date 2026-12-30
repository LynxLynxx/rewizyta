import 'package:rewizyta_models/rewizyta_models.dart';

/// The user's trades and service types, seeded from the default catalogue
/// ([TradeTemplate], [ServiceTypeTemplate]).
abstract interface class CatalogService() {
  /// Live trades, archived ones included, in the user's order.
  Stream<List<Trade>> watchTrades();

  /// Live service types, archived ones included, in the user's order.
  Stream<List<ServiceType>> watchServiceTypes();

  /// Adds a trade of the user's own after the others. Throws
  /// [TradeValidationException] when [name] is blank.
  Future<void> addTrade(String name);

  /// Adds a service type under [tradeId] after the others, or with [id]
  /// edits that one. A changed cycle moves the due dates of all its equipment
  /// in the same transaction. A blank [name] on a default brings its
  /// localized name back. Throws [ServiceTypeValidationException] when
  /// [cycleMonths] is outside 1 to [ServiceType.maxCycleMonths] or a type
  /// without a default has no name, and
  /// [ServiceTypeNotFoundException] for an unknown [id].
  Future<void> saveServiceType({
    String? id,
    required String tradeId,
    required String name,
    required int cycleMonths,
    int? defaultPriceGrosze,
    bool isArchived = false,
  });

  /// Whether the account never had a catalogue: no live service type, no
  /// default (deleted ones included) and no default the server purged.
  /// Read from the local database, so it means something only once the
  /// first pull is stored.
  Future<bool> isUntouched();

  /// Copies the whole default catalogue when the user never had a catalogue.
  /// Called by skipping the first-run screen, and by the client form, which in
  /// a build without a backend has no first-run gate before it. Signed in
  /// before the first pull has finished, does nothing. Copies only when
  /// [isUntouched]; with or without a copy, clears
  /// `SyncStatus.needsOnboarding`. The user is the
  /// one signed in when called: a sign-out or account switch before the writes
  /// start writes nothing and completes normally; one during them leaves every
  /// id that user's.
  Future<void> ensureDefaults();

  /// Copies [trades] and their service types into the user's rows, in one
  /// transaction, without a name (the UI localizes the template until the
  /// user renames it). Used by onboarding and by "restore defaults": a
  /// template the user already has is left as it is, a soft-deleted one is
  /// restored with the user's values, and only a missing one is copied.
  /// Signed in before the first pull has finished, throws
  /// [CatalogNotSyncedException]: the phone does not know yet what the account
  /// holds, so a copy could add trades it never picked. A new row gets an old
  /// `updated_at`, so it never replaces an edit made on another phone.
  /// A copy clears `SyncStatus.needsOnboarding`. The user is
  /// the one signed in when called: a sign-out or account switch before the
  /// writes start writes nothing, leaves the flag and throws
  /// [CatalogNotSyncedException]; one during them leaves every id that user's.
  Future<void> copyDefaults(Iterable<TradeTemplate> trades);

  /// Remembers which of [ids], rows the server purged, are the signed-in
  /// account's default-catalogue ids. Those stay tombstoned, so a default
  /// copied again takes a fresh v4 id, and [ensureDefaults] counts it as a
  /// default the user deleted. Called by the sync with every purged trade
  /// and service type.
  Future<void> recordPurged(Iterable<String> ids);

  /// Keeps the equipment of service types the server purged while this phone
  /// still has equipment on them (deleted or not; created offline, say): a
  /// live copy of each with the id `UUID v5(namespace: the purged id, name:
  /// 'recreated')`, so two phones converge on one row, no `template` (a
  /// default the user re-added keeps its own), the catalogue's name when the
  /// row had none, and every other value kept. Every such equipment row moves
  /// to the copy. A copy already here is reused as it is. Both go to the
  /// outbox; the caller then deletes the purged types (docs/BACKEND_SCHEMA.md,
  /// "What the phone does with `purged`").
  Future<void> recreateServiceTypes(Iterable<String> ids);
}
