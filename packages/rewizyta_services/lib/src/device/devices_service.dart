/// Keeps this phone's `devices` row (docs/BACKEND_SCHEMA.md, "devices") in
/// step with the session and the push token, so the server can reach the
/// phone. The row goes through the outbox; `SyncService` pushes it.
abstract interface class DevicesService() {
  /// Subscribes to the session and the token. Called once, from bootstrap.
  void init();

  Future<void> dispose();
}
