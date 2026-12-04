import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Logowanie's steps. Sign in is the start; every other step goes back to it.
enum SignInStep() {
  signIn,
  signUp,

  /// The code from the sign-up mail.
  confirmSignUp,

  /// The e-mail to mail a reset code to.
  requestReset,

  /// The reset code and the new password.
  resetPassword,
}

/// Logowanie. [email], [password] and [code] hold what the user typed; the
/// getters read them with the rules `AuthService` enforces, so a call the
/// service would reject is never offered. On [SignInStep.resetPassword],
/// [password] is the new one.
final class const SignInState({
  final SignInStep step = SignInStep.signIn,
  final String email = '',
  final String password = '',
  final String code = '',
  final bool isBusy = false,
}) with Equatable {
  bool get isEmailValid => isEmailAddress(email);

  /// Only new passwords have a minimum; sign-in takes what the account has.
  bool get isNewPasswordValid => password.length >= minPasswordLength;

  bool get isCodeValid => codeDigits(code).length == codeLength;

  /// Named under the field once something is typed; an empty field only
  /// keeps submit disabled.
  SignInFieldError? get emailError =>
      email.trim().isEmpty || isEmailValid ? null : SignInFieldError.emailInvalid;

  SignInFieldError? get codeError =>
      code.trim().isEmpty || isCodeValid ? null : SignInFieldError.codeInvalid;

  bool get canSubmit {
    if (isBusy) return false;
    return switch (step) {
      SignInStep.signIn => isEmailValid && password.isNotEmpty,
      SignInStep.signUp => isEmailValid && isNewPasswordValid,
      SignInStep.confirmSignUp => isCodeValid,
      SignInStep.requestReset => isEmailValid,
      SignInStep.resetPassword => isCodeValid && isNewPasswordValid,
    };
  }

  SignInState copyWith({
    SignInStep? step,
    String? email,
    String? password,
    String? code,
    bool? isBusy,
  }) {
    return SignInState(
      step: step ?? this.step,
      email: email ?? this.email,
      password: password ?? this.password,
      code: code ?? this.code,
      isBusy: isBusy ?? this.isBusy,
    );
  }

  @override
  List<Object?> get props => [step, email, password, code, isBusy];

  /// Without what was typed: AppBlocObserver logs every state.
  @override
  String toString() => 'SignInState(step: $step, isBusy: $isBusy)';
}

enum SignInSignal() {
  /// A new code was mailed.
  codeSent,
}
