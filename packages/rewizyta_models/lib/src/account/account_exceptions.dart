/// Thrown by every account call that fails (`export-account`, `delete-account`,
/// `redeem-promo`), a refused promo code aside. It carries the reason only: the
/// server's answer may hold personal data.
final class const AccountFailedException(final AccountFailure failure) implements Exception {
  @override
  String toString() => 'AccountFailedException($failure)';
}

/// The server refused the promo code. It never carries the code.
final class const PromoRefusedException(final PromoRefusal refusal) implements Exception {
  @override
  String toString() => 'PromoRefusedException($refusal)';
}

/// The export is the server's copy, and [count] changes on the phone have not
/// reached it.
final class const UnsentChangesException(final int count) implements Exception {
  @override
  String toString() => 'UnsentChangesException($count)';
}

/// The deletion request was sent and no answer says whether the account is gone.
/// It carries nothing: the attempt's password and account stay in the service.
final class const DeletionUnconfirmedException() implements Exception {
  @override
  String toString() => 'DeletionUnconfirmedException()';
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

/// Why the server refused a promo code.
enum PromoRefusal() {
  /// No such code, or not the shape of one.
  unknownCode,

  /// Another account has used it.
  codeUsed,

  /// The code's address has not been confirmed.
  unconfirmed,

  /// The account has already used another code.
  accountRedeemed,

  /// Too many tries in an hour.
  rateLimited,
}
