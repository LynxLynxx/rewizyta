/// Thrown by every `export-account` or `delete-account` call that fails. It
/// carries the reason only: the server's answer may hold personal data.
final class const AccountFailedException(final AccountFailure failure) implements Exception {
  @override
  String toString() => 'AccountFailedException($failure)';
}

/// The export is the server's copy, and [count] changes on the phone have not
/// reached it.
final class const UnsentChangesException(final int count) implements Exception {
  @override
  String toString() => 'UnsentChangesException($count)';
}

/// Why an account call failed.
enum AccountFailure() {
  /// No answer from the server: no connection, or a timeout.
  offline,

  /// The server refused the session (expired or revoked).
  unauthorized,

  /// The deletion needs a password sign-in from the last five minutes.
  reauthenticationRequired,

  /// The account holds no such client.
  notFound,

  /// The server answered with an error or a response the phone cannot read.
  server,
}
