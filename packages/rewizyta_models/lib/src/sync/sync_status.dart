import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/src/sync/sync_exceptions.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// Where the sync stands, for the offline banner ("2 do wysłania",
/// docs/APP_FLOW.md, "Cross-cutting behaviour"). Kept in memory: a restart
/// starts from the outbox count and no run yet.
final class const SyncStatus({
  final int pendingCount = 0,
  final bool isSyncing = false,
  final DateTime? lastSyncedAt,
  final SyncFailure? lastError,
}) with Equatable {
  SyncStatus copyWith({
    int? pendingCount,
    bool? isSyncing,
    Optional<DateTime>? lastSyncedAt,
    Optional<SyncFailure>? lastError,
  }) {
    return SyncStatus(
      pendingCount: pendingCount ?? this.pendingCount,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: lastSyncedAt.dataOr(this.lastSyncedAt),
      lastError: lastError.dataOr(this.lastError),
    );
  }

  @override
  List<Object?> get props => [pendingCount, isSyncing, lastSyncedAt, lastError];
}
