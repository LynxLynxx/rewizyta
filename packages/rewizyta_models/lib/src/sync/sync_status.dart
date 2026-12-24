import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/sync/sync_exceptions.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// Where the sync stands, for the offline banner ("2 do wysłania",
/// docs/APP_FLOW.md, "Cross-cutting behaviour") and the restore screen. Kept
/// in memory: a restart starts from the outbox count and no run yet, with
/// [restoredUserId] read from the local database.
///
/// [isOnline] is the phone's connection, true until it reports otherwise and
/// always true in a build without a backend, where nothing is ever sent.
///
/// [restoredUserId] is the account whose first pull has completed on this
/// phone, so whose data the local database holds; null on a new phone,
/// during an unfinished restore and after a wipe.
final class const SyncStatus({
  final int pendingCount = 0,
  final bool isSyncing = false,
  final bool isOnline = true,
  final SyncFailure? lastError,
  final String? restoredUserId,
}) with Equatable {
  SyncStatus copyWith({
    int? pendingCount,
    bool? isSyncing,
    bool? isOnline,
    Optional<SyncFailure>? lastError,
    Optional<String>? restoredUserId,
  }) {
    return SyncStatus(
      pendingCount: pendingCount ?? this.pendingCount,
      isSyncing: isSyncing ?? this.isSyncing,
      isOnline: isOnline ?? this.isOnline,
      lastError: lastError.dataOr(this.lastError),
      restoredUserId: restoredUserId.dataOr(this.restoredUserId),
    );
  }

  @override
  List<Object?> get props => [pendingCount, isSyncing, isOnline, lastError, restoredUserId];
}
