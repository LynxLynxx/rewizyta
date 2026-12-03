import 'package:rewizyta_models/rewizyta_models.dart';

/// Keeps the phone and the server in step (docs/TRD.md, "Offline-first
/// sync"): pushes the outbox, then pulls what changed, while someone is
/// signed in. The phone holds one account's data: another account's sign-in
/// wipes it first, after the user agrees when changes are unsent. Runs on its
/// own: at start and on every sign-in, when the connection returns, and
/// shortly after local writes; a failed run retries with a growing delay.
/// Nothing here waits on the UI or makes it wait.
abstract interface class SyncService() {
  /// Reads which account's data the phone holds, then subscribes to the
  /// session, the connection and the outbox. Called once, from bootstrap,
  /// which awaits it so the router's gate knows [isRestored] before the first
  /// screen, without the network.
  Future<void> init();

  /// Whether the phone holds the signed-in account's data: that account's
  /// first pull has completed here. False without a session, on a new phone,
  /// during an unfinished restore and while another account's data is still
  /// here. What the router's restore gate reads; [watchStatus] emits when it
  /// changes, a session change aside.
  bool get isRestored;

  /// Push, then pull. One run at a time: a call during a run asks for one
  /// more and completes with it. Does nothing without a session. Never
  /// throws: the outcome is in [status]. A phone's first pull (the restore
  /// on a new phone) is this call too.
  Future<void> sync();

  /// Discards the data of the account the phone held before the signed-in
  /// one, its unsent changes included (`SyncFailure.otherAccount`), then
  /// restores the signed-in account. Never throws.
  Future<void> wipeOtherAccount();

  SyncStatus get status;

  /// The current status on subscribe, then every change.
  Stream<SyncStatus> watchStatus();

  Future<void> dispose();
}
