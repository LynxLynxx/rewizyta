/// Thrown when the local database cannot be keyed, read or encrypted. It never
/// carries the SQLite error itself: that error's text quotes the statement, and
/// the statement holds the key. [resultCode] is SQLite's primary result code.
final class const DatabaseEncryptionException(
  final DatabaseEncryptionError error, [
  final int? resultCode,
]) implements Exception {
  @override
  String toString() => 'DatabaseEncryptionException($error, $resultCode)';
}

/// The database was deleted because its key is lost, and a new one started.
/// Only ever reported, never thrown.
final class const DatabaseResetException() implements Exception;

enum DatabaseEncryptionError() {
  /// The SQLite in this build is not SQLCipher: it would ignore the key.
  cipherMissing,

  /// The keystore holds something that is not 64 hex characters.
  malformedKey,

  /// The database could not be keyed or read with the key.
  unreadable,

  /// The one-time encryption of a plain database failed; the file is as it was.
  encryptionFailed,
}
