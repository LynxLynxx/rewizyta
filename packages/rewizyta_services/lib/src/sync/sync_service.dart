import 'package:rewizyta_models/rewizyta_models.dart';

/// Keeps the phone and the server in step (docs/TRD.md, "Offline-first
/// sync"): pushes the outbox, then pulls what changed, while someone is
/// signed in. Runs on its own: at start and on every sign-in, when the
/// connection returns, and shortly after local writes; a failed run retries
/// with a growing delay. Nothing here waits on the UI or makes it wait.
abstract interface class SyncService() {
  /// Subscribes to the session, the connection and the outbox. Called once,
  /// from bootstrap.
  void init();

  /// Push, then pull. One run at a time: a call during a run asks for one
  /// more and completes with it. Does nothing without a session. Never
  /// throws: the outcome is in [status]. A phone's first pull (the restore
  /// on a new phone) is this call too.
  Future<void> sync();

  SyncStatus get status;

  /// The current status on subscribe, then every change.
  Stream<SyncStatus> watchStatus();

  Future<void> dispose();
}
