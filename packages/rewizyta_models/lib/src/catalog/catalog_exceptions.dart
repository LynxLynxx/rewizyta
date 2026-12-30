/// Thrown when the default catalogue cannot be copied yet: the account is
/// signed in and its first sync has not finished, so a copy made now could
/// add trades the account never picked.
final class const CatalogNotSyncedException() implements Exception {
  @override
  String toString() => 'CatalogNotSyncedException';
}
