import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/account/account_signal.dart';
import 'package:rewizyta_blocs/src/account/account_state.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Account screen: holds the account's e-mail, signs out, knows whether changes
/// are still unsent, so the screen can warn first, changes the answer about
/// analytics, and exports the account's data. The client card provides it too,
/// to export one client. Not `final`: widget tests mock cubits.
class AccountCubit(
  final AuthService _authService,
  final SyncService _syncService,
  final AnalyticsConsentService _consentService,
  final AccountService _accountService,
) extends Cubit<AccountState>
    with
        SubscriptionManagerMixin<AccountState>,
        BlocErrorEmitterMixin<AccountState>,
        BlocSignalEmitterMixin<AccountExportHasUnsent, AccountState> {
  this
    : super(
        AccountState(
          pendingCount: _syncService.status.pendingCount,
          consent: _consentService.consent,
          email: _authService.email,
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

  /// Fetches the account's ZIP, or the one with [clientId]'s data only, and
  /// hands it to [share]; running until that returns, and a call made meanwhile
  /// is dropped. The ZIP never enters the state, and a closed cubit hands it to
  /// nobody. Unsent changes end in [AccountExportHasUnsent] instead, unless
  /// [ignoreUnsent].
  Future<void> exportData({
    required Future<void> Function(Uint8List zip) share,
    String? clientId,
    bool ignoreUnsent = false,
  }) async {
    if (state.isExporting) return;
    emit(state.copyWith(exportStatus: AccountExportStatus.running));
    try {
      final zip = await _accountService.fetchExport(
        clientId: clientId,
        ignoreUnsent: ignoreUnsent,
      );
      if (isClosed) return;
      await share(zip);
    } on UnsentChangesException catch (error) {
      emitSignal(AccountExportHasUnsent(count: error.count));
    } on AccountFailedException catch (error) {
      emitError(LocalizedException.create(error));
    } on Exception {
      // The share sheet did not open, or something unforeseen: the same text
      // as a server error. The exception is dropped, so nothing of the export
      // can end up in a log through it.
      emitError(const LocalizedAccountFailedException(AccountFailure.server));
    } finally {
      if (!isClosed) emit(state.copyWith(exportStatus: AccountExportStatus.idle));
    }
  }

  /// The gate returns to Logowanie; the local data, unsent changes included,
  /// stays on the phone. Never throws.
  Future<void> signOut() => _authService.signOut();
}
