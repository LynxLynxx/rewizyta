import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/sign_in/sign_in_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Logowanie: sign in, create an account confirmed by the mailed code, reset
/// the password with the mailed code. A successful sign-in, confirmation or
/// reset needs no state of its own: the session changes and the router's gate
/// leaves the page, closing this cubit.
class SignInCubit(final AuthService _authService)
    extends Cubit<SignInState>
    with BlocErrorEmitterMixin<SignInState>, BlocSignalEmitterMixin<SignInSignal, SignInState> {
  this : super(const SignInState());

  void update({String? email, String? password, String? code}) {
    emit(state.copyWith(email: email, password: password, code: code));
  }

  /// Keeps the e-mail; a reset starts with an empty new password. Ignored
  /// while a call runs, so its result never lands on a step the user left.
  void goTo(SignInStep step) {
    if (state.isBusy) return;
    emit(_at(step));
  }

  Future<void> submit() async {
    if (!state.canSubmit) return;
    final SignInState(:step, :email, :password, :code) = state;
    await _run(() async {
      switch (step) {
        case SignInStep.signIn:
          await _authService.signIn(email: email, password: password);
        case SignInStep.signUp:
          await _authService.signUp(email: email, password: password);
          return SignInStep.confirmSignUp;
        case SignInStep.confirmSignUp:
          await _authService.confirmSignUp(email: email, code: code);
        case SignInStep.requestReset:
          await _authService.sendPasswordResetCode(email);
          return SignInStep.resetPassword;
        case SignInStep.resetPassword:
          await _authService.resetPassword(email: email, code: code, newPassword: password);
      }
      return null;
    });
  }

  /// A new code for the current step: the sign-up code or the reset code.
  Future<void> resendCode() async {
    final SignInState(:step, :email) = state;
    await _run(() async {
      if (step == SignInStep.resetPassword) {
        await _authService.sendPasswordResetCode(email);
      } else {
        await _authService.resendSignUpCode(email);
      }
      emitSignal(SignInSignal.codeSent);
      return null;
    });
  }

  /// Runs [call] once at a time; on success moves to the step it returns.
  Future<void> _run(Future<SignInStep?> Function() call) async {
    if (state.isBusy) return;
    emit(state.copyWith(isBusy: true));
    try {
      final next = await call();
      if (isClosed) return;
      emit((next == null ? state : _at(next)).copyWith(isBusy: false));
    } on AuthFailedException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isBusy: false));
      switch (error.failure) {
        // The service mailed a new code; the code step takes it.
        case AuthFailure.emailNotConfirmed:
          emit(_at(SignInStep.confirmSignUp));
        // The code is spent: back to asking for a new one.
        case AuthFailure.resetIncomplete:
          emit(_at(SignInStep.requestReset));
          emitError(LocalizedException.create(error));
        case _:
          emitError(LocalizedException.create(error));
      }
    } on Exception catch (error, st) {
      if (isClosed) return;
      emit(state.copyWith(isBusy: false));
      // Not an auth failure: a bug. Reported through AppBlocObserver.
      addError(error, st);
      emitError(LocalizedException.create(error));
    }
  }

  SignInState _at(SignInStep step) {
    final isReset = step == SignInStep.requestReset || step == SignInStep.resetPassword;
    return state.copyWith(step: step, code: '', password: isReset ? '' : null);
  }
}
