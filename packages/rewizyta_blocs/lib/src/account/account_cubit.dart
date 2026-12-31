import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/account/account_state.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Account screen: signs out, knows whether changes are still unsent, so the screen can
/// warn first, and changes the answer about analytics. Not `final`: widget
/// tests mock cubits.
class AccountCubit(
  final AuthService _authService,
  final SyncService _syncService,
  final AnalyticsConsentService _consentService,
) extends Cubit<AccountState>
    with SubscriptionManagerMixin<AccountState>, BlocErrorEmitterMixin<AccountState> {
  this
    : super(
        AccountState(
          pendingCount: _syncService.status.pendingCount,
          consent: _consentService.consent,
        ),
      );

  bool _storingAnswer = false;

  void init() {
    subscribe(#status, _syncService.watchStatus(), (status) {
      emit(state.copyWith(pendingCount: status.pendingCount));
    });
    subscribe(#consent, _consentService.watch(), (consent) {
      emit(state.copyWith(consent: consent));
    });
  }

  /// The state follows the service, so a failed write leaves it as it was.
  /// A call made while the previous one is still being stored is dropped.
  Future<void> setAnalyticsGranted({required bool granted}) async {
    if (_storingAnswer) return;
    _storingAnswer = true;
    try {
      await _consentService.setGranted(granted: granted);
    } on Exception catch (error) {
      emitError(LocalizedException.create(error));
    } finally {
      _storingAnswer = false;
    }
  }

  /// The gate returns to Logowanie; the local data, unsent changes included,
  /// stays on the phone. Never throws.
  Future<void> signOut() => _authService.signOut();
}
