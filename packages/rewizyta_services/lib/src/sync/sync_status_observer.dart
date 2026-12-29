import 'package:rewizyta_models/rewizyta_models.dart';

/// Where the sync stands, for every reader (the offline banner, the restore
/// screen). `SyncService` writes it; cubits read it through `SyncService`.
/// The one exception: `CatalogService` clears [SyncStatus.needsOnboarding].
abstract interface class SyncStatusObserver() {
  SyncStatus get status;

  /// Ignores a value equal to the current one.
  set status(SyncStatus value);

  /// The current status on subscribe, then every change.
  Stream<SyncStatus> watchStatus();

  Future<void> dispose();
}
