/// Keeps this phone's `devices` row (docs/BACKEND_SCHEMA.md, "devices") in
/// step with the session and the push token, so the server can reach the
/// phone. The row goes through the outbox; `SyncService` pushes it.
abstract interface class DevicesService() {
  /// Subscribes to the session, the token and the account the phone holds
  /// (`SyncStatus.restoredUserId`). Called once, from bootstrap.
  void init();

  /// The sync's `devices` ids the server purged. When this phone's own row is
  /// among them (it was soft-deleted for a month), its id stays tombstoned:
  /// the phone mints a new `sync_state.device_id`, so a new row id, and
  /// registers again. Another phone's row changes nothing. Never throws.
  Future<void> applyPurged(Iterable<String> ids);

  Future<void> dispose();
}
