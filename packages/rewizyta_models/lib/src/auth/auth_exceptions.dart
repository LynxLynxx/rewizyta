/// Thrown by every sign-in, sign-up and password call that fails.
final class const AuthFailedException(final AuthFailure failure) implements Exception {
  @override
  String toString() => 'AuthFailedException($failure)';
}

/// Why an auth call failed. Localized in the view-model layer.
enum AuthFailure() {
  /// Wrong e-mail or password.
  invalidCredentials,

  /// The account exists but its e-mail was never confirmed with the code.
  emailNotConfirmed,

  /// Sign-up with an address that already has an account.
  emailTaken,

  /// Not an e-mail address.
  invalidEmail,

  /// A new password shorter than `minPasswordLength`, or one the server's
  /// password rules reject.
  weakPassword,

  /// The code from the mail is wrong or has expired.
  invalidCode,

  /// The reset code was accepted but the new password was not saved; the
  /// code is spent, so the user asks for a new one.
  resetIncomplete,

  /// The new password was sent and no usable answer came, so it may or may
  /// not be saved.
  passwordUnconfirmed,

  /// Too many attempts or mails; the server asks to wait.
  rateLimited,

  /// No connection to the server.
  offline,

  /// Anything else the server answered. Shown, so a button never does
  /// nothing.
  unknown,
}
