/// Rows by table, the shape `sync_push` takes and `sync_pull` returns: each
/// row is its DTO's JSON (docs/BACKEND_SCHEMA.md, "The wire contract").
typedef SyncChanges = Map<String, List<Map<String, dynamic>>>;

/// One pending change: the row as its DTO's JSON when it was written.
final class const OutboxEntry({
  required final int id,
  required final String entity,
  required final String entityId,
  required final Map<String, dynamic> payload,
});

/// A row the server sent that the phone did not store: [error] says why
/// (`UnknownEnumValueException`, a decode error, `SyncRowSkippedException`, a
/// local constraint). [id] is null when the row has no readable key.
final class const SkippedRow({
  required final String table,
  required final String? id,
  required final Object error,
});

/// What an apply did: the rows it skipped, and the equipment whose due-date
/// caches the stored rows can move (written equipment, the equipment of
/// written visits and visit items, of written service types), which the
/// caller recomputes in the same transaction. The equipment of a skipped
/// visit or visit item is in [incompleteEquipmentIds] instead: the phone
/// lacks part of its history, so its cache must stay as pulled.
final class const AppliedRows({
  required final List<SkippedRow> skipped,
  required final Set<String> equipmentIds,
  final Set<String> incompleteEquipmentIds = const {},
});

/// The outbox and the rows the server sends back, for `SyncService`. Local
/// only: nothing here writes an outbox entry.
abstract interface class SyncRepository() {
  /// The synced tables in push and apply order, parents first.
  static const tables = [
    'profiles',
    'trades',
    'service_types',
    'clients',
    'equipment',
    'appointments',
    'visits',
    'visit_items',
    'devices',
    'reminders',
  ];

  /// Up to [limit] pending entries after [after], in [tables] order, then by
  /// id. Paging with [after] passes over the rows the server rejected.
  Future<List<OutboxEntry>> pending({required int limit, OutboxEntry? after});

  /// Deletes the entries by their local id. A write since they were read
  /// replaced its entry with a new id, which stays.
  Future<void> acknowledge(Iterable<int> ids);

  /// Counts an attempt and keeps the message, per entry id.
  Future<void> recordFailures(Map<int, String> errors);

  /// The pending count and the newest entry id (null when empty). Every
  /// local write adds a new id, even one that replaces a pending entry.
  Stream<({int count, int? lastId})> watchOutbox();

  /// Stores the pulled rows newer than the local copy (`updated_at`, compared
  /// as instants).
  Future<AppliedRows> applyPulled(SyncChanges changes);

  /// Stores the server's version of rows the push lost or the server refused,
  /// except a row with a pending entry (a write made during the push, which
  /// the next push sends).
  Future<AppliedRows> applyStale(SyncChanges changes);

  /// Deletes the local data of the account the phone holds, in one
  /// transaction: every synced table, the outbox (unsent changes included),
  /// all of `sync_state` (the device id too: it names the previous account's
  /// `devices` row) and that account's progress in `app_settings`. Device
  /// preferences such as the theme stay. `SyncService` calls it when another
  /// account signs in.
  Future<void> wipe();
}
