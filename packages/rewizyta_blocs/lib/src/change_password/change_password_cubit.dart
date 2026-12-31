import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/change_password/change_password_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The password change sheet. The outcome also comes back from [submit],
/// because the sheet, and this cubit with it, may be gone before it is known.
/// Not `final`: widget tests mock cubits.
class ChangePasswordCubit(final AccountService _accountService) extends Cubit<ChangePasswordState> {
  this : super(const ChangePasswordState());

  /// An edit of the current password takes back that it was refused.
  void update({String? currentPassword, String? newPassword}) => emit(
    state.copyWith(
      currentPassword: currentPassword,
      newPassword: newPassword,
      failure: currentPassword != null && state.isWrongPassword ? const Optional.empty() : null,
    ),
  );

  /// Completes with the outcome also when the cubit was closed meanwhile. A
  /// call that may not run gives (isChanged: false, error: null).
  Future<({bool isChanged, LocalizedException? error})> submit() async {
    if (!state.canSubmit) return (isChanged: false, error: null);
    final ChangePasswordState(:currentPassword, :newPassword) = state;
    emit(state.copyWith(status: ChangePasswordStatus.saving, failure: const Optional.empty()));
    try {
      await _accountService.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } on Object catch (error, st) {
      // Not a failure the service names: a bug. Reported by its type only, as
      // its message could hold a password or the e-mail.
      if (error is! AuthFailedException) {
        addError(StateError('Password change failed: ${error.runtimeType}'), st);
      }
      final failure = LocalizedException.create(error);
      if (!isClosed) {
        emit(state.copyWith(status: ChangePasswordStatus.editing, failure: Optional(failure)));
      }
      return (isChanged: false, error: failure);
    }
    if (!isClosed) emit(state.copyWith(status: ChangePasswordStatus.saved));
    return (isChanged: true, error: null);
  }
}
