/// Thrown by every sync call that fails. A failed call acknowledges nothing:
/// the outbox keeps every row it sent.
final class const SyncFailedException(final SyncFailure failure) implements Exception {
  @override
  String toString() => 'SyncFailedException($failure)';
}

/// Why the sync skipped a row the server sent, besides a value the build
/// cannot decode (`UnknownEnumValueException`, a missing field). Reported,
/// never thrown to a caller.
final class const SyncRowSkippedException(final String table, final SyncRowSkip reason)
    implements Exception {
  @override
  String toString() => 'SyncRowSkippedException($table, $reason)';
}

enum SyncRowSkip() {
  /// A table this build does not sync.
  unknownTable,

  /// A row whose parent the phone does not hold, because the sync skipped it.
  missingParent,

  /// A row a local constraint refused, e.g. the unique `template_key` of a
  /// default this phone copied under another id. The database error is not
  /// kept: its message quotes the row's values.
  localConflict,
}

/// Why a sync call failed.
enum SyncFailure() {
  /// No answer from the server: no connection, or a timeout.
  offline,

  /// The server refused the session (expired or revoked), or the phone holds
  /// another account's rows.
  unauthorized,

  /// The server answered with an error or a response the phone cannot read.
  server,
}
