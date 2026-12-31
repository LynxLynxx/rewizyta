/// Which account's rows the local database holds. Apart from `SyncService`, so
/// that a reader of the database (the caller card) builds no network and no
/// reporting.
abstract interface class SyncOwnerService() {
  /// The user id of that account; null before the first sync.
  Future<String?> read();
}
