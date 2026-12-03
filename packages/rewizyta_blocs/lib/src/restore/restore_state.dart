import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// The restore screen: the first pull of the signed-in account. Leaving it
/// is the gate's job, so there is no "done" state.
sealed class const RestoreState() with Equatable {
  @override
  List<Object?> get props => const [];
}

/// The pull is running, or about to start.
final class const RestoreRunning() extends RestoreState;

/// The last run failed; the service retries on its own, the user may sooner.
final class const RestoreFailed(final SyncFailure failure) extends RestoreState {
  @override
  List<Object?> get props => [failure];
}

/// The phone holds another account's data with [unsentCount] changes that
/// never reached the server; the user discards them or signs out.
final class const RestoreOtherAccount(final int unsentCount) extends RestoreState {
  @override
  List<Object?> get props => [unsentCount];
}
