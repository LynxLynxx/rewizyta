import 'package:rewizyta_models/rewizyta_models.dart';

/// The auth server behind the app. `SupabaseAuthApi` in
/// apps/mobile/lib/app/integrations/ talks to Supabase Auth; `NoopAuthApi`
/// stands in for a build without a backend. Every call that fails throws
/// [AuthFailedException]. Codes, never links: the mail carries a 6-digit code
/// the user types into the app.
abstract interface class AuthApi() {
  /// The session persisted on the phone, or null. Never a network call, so
  /// an offline start with an expired token still has its session.
  UserSession? get currentSession;

  /// The address of the signed-in account, or null. Known without the network.
  String? get email;

  /// Every session change. A refresh that fails offline or on a server error
  /// keeps the session; only a definitive sign-out from the server (a revoked
  /// refresh token, a deleted user) emits null.
  Stream<UserSession?> watchSession();

  Future<void> signIn({required String email, required String password});

  /// Creates the account; the server mails the code that [confirmSignUp]
  /// takes. Throws [AuthFailure.emailTaken] for an address with an account.
  Future<void> signUp({required String email, required String password});

  Future<void> confirmSignUp({required String email, required String code});

  Future<void> resendSignUpCode(String email);

  Future<void> sendPasswordResetCode(String email);

  /// Checks [code] and saves [newPassword]. If the code checks out but the
  /// password is not saved, signs out locally and throws
  /// [AuthFailure.resetIncomplete]: the code is spent.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  /// Saves a new password for the signed-in account. The server wants a
  /// session from the last 24 hours. Throws [AuthFailure.passwordUnconfirmed]
  /// when no usable answer comes.
  Future<void> updatePassword(String newPassword);

  /// Ends the session on this phone, offline too: the local session goes
  /// before the server hears of it. Never throws.
  Future<void> signOut();
}
