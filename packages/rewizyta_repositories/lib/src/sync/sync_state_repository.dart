/// Keys of the local `sync_state` table, stored in snake_case.
enum SyncStateKey() {
  /// Server time returned by the last successful pull.
  lastPulledAt,
  lastPushAt,

  /// This phone's id, minted by `DevicesService` on first use; the `devices`
  /// row id is UUID v5 of it in the user's id.
  deviceId,

  /// The account whose rows this phone syncs, stored by the first run. A
  /// session for another account does not sync (the local tables are not
  /// keyed by user).
  userId,
}

/// The sync's own bookkeeping. Local only: nothing here reaches the outbox.
abstract interface class SyncStateRepository() {
  Future<String?> read(SyncStateKey key);

  /// Stores [value], or removes the key when it is null.
  Future<void> write(SyncStateKey key, String? value);
}
