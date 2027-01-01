import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/delete_account/delete_account_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The account deletion sheet. The outcome also comes back from [submit],
/// because the sheet, and this cubit with it, may be gone before it is known.
/// Not `final`: widget tests mock cubits.
class DeleteAccountCubit(final AccountService _accountService) extends Cubit<DeleteAccountState> {
  this : super(const DeleteAccountState());

  /// [word] is what the technician has to type.
  void init({required String word}) => emit(state.copyWith(expectedWord: word));

  /// An edit of the password takes back that it was refused.
  void update({String? password, String? word}) => emit(
    state.copyWith(
      password: password,
      word: word,
      failure: password != null && state.isWrongPassword ? const Optional.empty() : null,
    ),
  );

  /// Completes with the outcome also when the cubit was closed meanwhile. A
  /// call that may not run gives (isDeleted: false, error: null).
  Future<({bool isDeleted, LocalizedException? error})> submit() async {
    if (!state.canSubmit) return (isDeleted: false, error: null);
    final password = state.password;
    emit(state.copyWith(status: DeleteAccountStatus.deleting, failure: const Optional.empty()));
    try {
      await _accountService.deleteAccount(password: password);
    } on Object catch (error, st) {
      // Not a failure the service names: a bug. Reported through AppBlocObserver.
      if (error is! AuthFailedException &&
          error is! AccountFailedException &&
          error is! DeletionUnconfirmedException) {
        addError(error, st);
      }
      final failure = LocalizedException.create(error);
      if (!isClosed) {
        emit(state.copyWith(status: DeleteAccountStatus.editing, failure: Optional(failure)));
      }
      return (isDeleted: false, error: failure);
    }
    if (!isClosed) emit(state.copyWith(status: DeleteAccountStatus.deleted));
    return (isDeleted: true, error: null);
  }
}
