import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/restore/restore_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// The restore screen (docs/APP_FLOW.md, "Start-up and gates"): follows the
/// sync while the signed-in account's first pull runs. The run starts on its
/// own with the session; the gate leaves the screen when it commits. Nothing
/// here throws: `sync()`, `wipeOtherAccount()` and `signOut()` never do.
/// Not `final`: widget tests mock cubits.
class RestoreCubit(final SyncService _syncService, final AuthService _authService)
    extends Cubit<RestoreState>
    with SubscriptionManagerMixin<RestoreState> {
  this : super(_stateOf(_syncService.status));

  void init() {
    subscribe(#status, _syncService.watchStatus(), (status) => emit(_stateOf(status)));
  }

  /// Only after a failure: a retry while the confirmation shows would flicker
  /// it under the user's finger, and one while running only queues another.
  Future<void> retry() async {
    if (state is RestoreFailed) await _syncService.sync();
  }

  /// "Usuń i kontynuuj".
  Future<void> wipeOtherAccount() => _syncService.wipeOtherAccount();

  /// "Wyloguj": the gate returns to Logowanie; the local data stays.
  Future<void> signOut() => _authService.signOut();

  static RestoreState _stateOf(SyncStatus status) => switch (status) {
    SyncStatus(isSyncing: true) || SyncStatus(lastError: null) => const RestoreRunning(),
    SyncStatus(lastError: SyncFailure.otherAccount, :final pendingCount) => RestoreOtherAccount(
      pendingCount,
    ),
    SyncStatus(lastError: final failure?) => RestoreFailed(failure),
  };
}
