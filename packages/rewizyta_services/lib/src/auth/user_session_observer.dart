import 'package:rewizyta_models/rewizyta_models.dart';

/// Who is signed in on this phone, for every service that needs to know
/// (sync, restore). `AuthService` writes it; other services read it and
/// cubits read it through `AuthService`. Null without a session, and always
/// null in a build without a backend.
abstract interface class UserSessionObserver() {
  UserSession? get session;

  /// Ignores a value equal to the current one, so a token refresh for the
  /// same user is not a change.
  set session(UserSession? value);

  /// The current session on subscribe, then every change.
  Stream<UserSession?> watchSession();

  Future<void> dispose();
}
