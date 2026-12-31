/// Keys of the local `sync_state` table, stored in snake_case.
enum SyncStateKey() {
  /// Server time returned by the last successful pull.
  lastPulledAt,

  /// This phone's id, minted by `DevicesService` on first use; the `devices`
  /// row id is UUID v5 of it in the user's id. A wipe keeps it.
  deviceId,

  /// The account whose rows this phone syncs, stored by the first run. The
  /// local tables are not keyed by user, so another account's sign-in wipes
  /// them first (`SyncRepository.wipe`).
  userId,

  /// Equipment whose history a pull skipped (an older build met a value it
  /// cannot decode), as a JSON list of ids. The cursor has moved past the
  /// skipped rows, so the sync never recomputes these caches: from part of
  /// the history it would push an older due date over the full one.
  incompleteEquipment,

  /// Default-catalogue ids the server purged, as a JSON list. Their v5 ids
  /// stay tombstoned, so a default copied again takes a v4 id.
  purgedDefaultIds,

  /// The user id of an account whose deletion was sent to the server. Removed
  /// once the account proves to be there; while it is set and that account is
  /// signed out, its data is wiped (`SyncService.wipeDeletedAccount`).
  deletionSentFor,
}

/// The sync's own bookkeeping. Local only: nothing here reaches the outbox.
abstract interface class SyncStateRepository() {
  Future<String?> read(SyncStateKey key);

  /// Stores [value], or removes the key when it is null.
  Future<void> write(SyncStateKey key, String? value);
}
