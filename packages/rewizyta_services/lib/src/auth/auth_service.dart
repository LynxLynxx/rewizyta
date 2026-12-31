import 'package:rewizyta_models/rewizyta_models.dart';

/// Sign-in, sign-up with a mailed code, and password reset with a mailed
/// code; the session the router's gate follows. Every call needs the server
/// and throws [AuthFailedException] when it fails, [AuthFailure.offline]
/// without a connection.
abstract interface class AuthService() {
  /// Seeds the session from the one persisted on the phone and follows the
  /// auth server's changes from then on. Called once, from bootstrap.
  void init();

  /// Null when nobody is signed in. Known without the network.
  UserSession? get session;

  /// The address of the signed-in account, or null. Known without the network.
  String? get email;

  /// The current session on subscribe, then every change.
  Stream<UserSession?> watchSession();

  /// Throws [AuthFailure.emailNotConfirmed] for an account whose code was
  /// never typed, after mailing a new code.
  Future<void> signIn({required String email, required String password});

  /// Mails the code [confirmSignUp] takes. The new password needs
  /// [minPasswordLength] characters.
  Future<void> signUp({required String email, required String password});

  Future<void> confirmSignUp({required String email, required String code});

  Future<void> resendSignUpCode(String email);

  Future<void> sendPasswordResetCode(String email);

  /// The session appears only once the new password is saved, so the gate
  /// never opens on a half-finished reset.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  /// Checks [currentPassword] by signing in with it, then saves [newPassword],
  /// which needs [minPasswordLength] characters. The session does not change.
  /// Without a session it throws [AuthFailure.unknown].
  Future<void> changePassword({required String currentPassword, required String newPassword});

  /// Signs the current account in again with [password], mailing no code; the
  /// session does not change. Without a session, and when it is signed out or
  /// becomes another account's while this waits, it throws [AuthFailure.unknown].
  Future<void> reauthenticate(String password);

  /// Runs [action] while no one else signs in or out: [signIn], [confirmSignUp],
  /// [resetPassword], [reauthenticate] (so [changePassword] too) and [signOut]
  /// wait for it. Throws what [action] throws, to this caller only. [action]
  /// starts at once unless another hold runs, and must not call any of those:
  /// that deadlocks.
  Future<T> holdSession<T>(Future<T> Function() action);

  /// Signs out on this phone, offline too; the gate returns to Logowanie.
  /// Leaves the local data as it is. Never throws.
  Future<void> signOut();

  Future<void> dispose();
}
