import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The one keystore configuration, for the session and the database key.
///
/// Android's default `resetOnError: true` deletes every stored value after any
/// keystore failure, which would destroy the database key; with false the call
/// throws and the values stay. iOS items are `first_unlock_this_device`, so
/// they never move to another device through a backup.
const deviceStorage = FlutterSecureStorage(
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  aOptions: AndroidOptions(resetOnError: false),
);

/// Where supabase_flutter keeps the session (access and refresh tokens) and
/// the PKCE code verifier: the platform keystore, not its default plain
/// SharedPreferences. On Android a Keystore key encrypts the values; on iOS
/// the keychain items are `first_unlock_this_device`, so they never move to
/// another device through a backup. The session is still read without the
/// network, so an offline start with an expired token stays signed in.
final class const SecureAuthStorage([final FlutterSecureStorage _storage = deviceStorage])
    extends LocalStorage
    implements GotrueAsyncStorage {
  static const sessionKey = 'supabase.session';

  /// What bootstrap gives `Supabase.initialize`. No deep links: the auth mail
  /// carries a code the user types, so there is no link to watch for.
  static const authOptions = FlutterAuthClientOptions(
    localStorage: SecureAuthStorage(),
    pkceAsyncStorage: SecureAuthStorage(),
    detectSessionInUri: false,
  );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  /// Null when the keystore can't be read (a cipher error), so the app still
  /// starts, signed out: supabase_flutter does not catch this read. Nothing is
  /// reset, so while the failure lasts, saving a new session throws too.
  @override
  Future<String?> accessToken() => _read(sessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: sessionKey, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: sessionKey);

  @override
  Future<String?> getItem({required String key}) => _read(key);

  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> removeItem({required String key}) => _storage.delete(key: key);

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } on PlatformException {
      return null;
    }
  }
}
