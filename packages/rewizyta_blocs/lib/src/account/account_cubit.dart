import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/account/account_state.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// Konto: signs out, and knows whether changes are still unsent, so the
/// screen can warn first. Not `final`: widget tests mock cubits.
class AccountCubit(final AuthService _authService, final SyncService _syncService)
    extends Cubit<AccountState>
    with SubscriptionManagerMixin<AccountState> {
  this : super(AccountState(pendingCount: _syncService.status.pendingCount));

  void init() {
    subscribe(#status, _syncService.watchStatus(), (status) {
      emit(AccountState(pendingCount: status.pendingCount));
    });
  }

  /// The gate returns to Logowanie; the local data, unsent changes included,
  /// stays on the phone. Never throws.
  Future<void> signOut() => _authService.signOut();
}
