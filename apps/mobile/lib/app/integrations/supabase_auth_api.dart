import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase Auth: e-mail and password, with the 6-digit code from the mail
/// typed into the app for the sign-up confirmation and the password reset.
/// supabase_flutter persists the session and restores it in
/// `Supabase.initialize` without a network call; the refresh after it is not
/// awaited.
final class SupabaseAuthApi(final GoTrueClient _auth) implements AuthApi {
  /// GoTrue and its http client set none; without it a weak connection hangs
  /// Logowanie, whose buttons wait while a call runs.
  static const timeout = Duration(seconds: 20);

  @override
  UserSession? get currentSession => _session(_auth.currentSession);

  @override
  String? get email => _auth.currentSession?.user.email;

  @override
  Stream<UserSession?> watchSession() => _auth.onAuthStateChange
      .map((state) => _session(state.session))
      // A refresh that fails offline or on a server error arrives as an error
      // and keeps the session; only `signedOut` (a revoked refresh token, a
      // deleted user) carries null.
      .handleError((Object _) {});

  @override
  Future<void> signIn({required String email, required String password}) =>
      _call(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<void> signUp({required String email, required String password}) async {
    final response = await _call(() => _auth.signUp(email: email, password: password));
    // With confirmations on, an address that already has a confirmed account
    // answers with a user without identities instead of an error.
    if (response.session == null && (response.user?.identities?.isEmpty ?? false)) {
      throw const AuthFailedException(AuthFailure.emailTaken);
    }
  }

  @override
  Future<void> confirmSignUp({required String email, required String code}) =>
      _call(() => _auth.verifyOTP(email: email, token: code, type: OtpType.email));

  @override
  Future<void> resendSignUpCode(String email) =>
      _call(() => _auth.resend(email: email, type: OtpType.signup));

  @override
  Future<void> sendPasswordResetCode(String email) =>
      _call(() => _auth.resetPasswordForEmail(email));

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    // Signs in with a recovery session; AuthService keeps it from the gate
    // until the password is saved.
    await _call(() => _auth.verifyOTP(email: email, token: code, type: OtpType.recovery));
    try {
      await _auth.updateUser(UserAttributes(password: newPassword)).timeout(timeout);
    } on Exception catch (error) {
      // The password already is the one typed.
      if (error is AuthException && error.code == 'same_password') return;
      // No half-recovered session stays behind: the code is spent, the user
      // asks for a new one. If the app dies between the two calls, the
      // recovery session is already persisted and the next start opens the
      // app with the old password; the window is one round trip. So is a
      // code check that times out and is answered later.
      try {
        // The default scope: this phone only.
        await _auth.signOut().timeout(timeout);
      } on Exception {
        // The local session is gone before signOut calls the server.
      }
      throw const AuthFailedException(AuthFailure.resetIncomplete);
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    try {
      final response = await _auth
          .updateUser(UserAttributes(password: newPassword))
          .timeout(timeout);
      if (response.user == null) {
        throw const AuthFailedException(AuthFailure.passwordUnconfirmed);
      }
    } on AuthFailedException {
      rethrow;
    } on AuthRetryableFetchException {
      // No response, or a 5xx: the server may have saved it before that.
      throw const AuthFailedException(AuthFailure.passwordUnconfirmed);
    } on AuthException catch (error) {
      // The password already is the one typed.
      if (error.code == 'same_password') return;
      throw authFailure(error);
    } on Exception {
      // A timeout, or an answer that does not parse.
      throw const AuthFailedException(AuthFailure.passwordUnconfirmed);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      // The default scope: this phone only.
      await _auth.signOut().timeout(timeout);
    } on Exception {
      // gotrue drops the local session and reports the sign-out before it
      // calls the server, so offline or on a server error it is done anyway.
    }
  }

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException {
      throw const AuthFailedException(AuthFailure.offline);
    } on AuthException catch (error) {
      throw authFailure(error);
    }
  }

  static UserSession? _session(Session? session) =>
      session == null ? null : UserSession(userId: session.user.id);
}

/// GoTrue's answer as the typed failure the app shows. Codes from gotrue's
/// `ErrorCode` plus GoTrue's `email_address_invalid`.
@visibleForTesting
AuthFailedException authFailure(AuthException error) {
  final failure = switch (error) {
    AuthWeakPasswordException() => AuthFailure.weakPassword,
    // No response at all; a 5xx carries its status.
    AuthRetryableFetchException(statusCode: null) => AuthFailure.offline,
    AuthException(code: 'invalid_credentials') => AuthFailure.invalidCredentials,
    AuthException(code: 'email_not_confirmed') => AuthFailure.emailNotConfirmed,
    AuthException(code: 'user_already_exists' || 'email_exists') => AuthFailure.emailTaken,
    AuthException(code: 'email_address_invalid' || 'validation_failed') => AuthFailure.invalidEmail,
    AuthException(code: 'weak_password') => AuthFailure.weakPassword,
    AuthException(code: 'otp_expired') => AuthFailure.invalidCode,
    AuthException(code: 'over_request_rate_limit' || 'over_email_send_rate_limit') =>
      AuthFailure.rateLimited,
    _ => AuthFailure.unknown,
  };
  return AuthFailedException(failure);
}
