import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/auth/auth_api.dart';
import 'package:rewizyta_services/src/auth/auth_service.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';

final class AuthServiceImpl(final AuthApi _api, final UserSessionObserver _observer)
    implements AuthService {
  StreamSubscription<UserSession?>? _subscription;

  /// True while a reset runs: the recovery session that checking the code
  /// creates stays out of the observer until the new password is saved.
  bool _isResetting = false;

  /// The account changePassword is signing in again, or null.
  UserSession? _reauthenticating;

  /// True when this phone signed out during that sign-in. The sign-in still
  /// saves its session, which must stay out of the observer.
  bool _signedOutMeanwhile = false;

  @override
  void init() {
    _observer.session = _api.currentSession;
    _subscription = _api.watchSession().listen((session) {
      if (_isResetting || (_signedOutMeanwhile && session == _reauthenticating)) return;
      _observer.session = session;
    });
  }

  @override
  UserSession? get session => _observer.session;

  @override
  String? get email => _api.email;

  @override
  Stream<UserSession?> watchSession() => _observer.watchSession();

  @override
  Future<void> signIn({required String email, required String password}) async {
    final address = _email(email);
    if (password.isEmpty) throw const AuthFailedException(AuthFailure.invalidCredentials);
    try {
      await _api.signIn(email: address, password: password);
    } on AuthFailedException catch (error) {
      if (error.failure != AuthFailure.emailNotConfirmed) rethrow;
      // The first code may have expired. A failed resend (offline, rate
      // limit) still leaves the user on the code step with that first code.
      try {
        await _api.resendSignUpCode(address);
      } on AuthFailedException {
        // Reported as emailNotConfirmed below either way.
      }
      rethrow;
    }
  }

  @override
  Future<void> signUp({required String email, required String password}) async {
    final address = _email(email);
    _checkNewPassword(password);
    await _api.signUp(email: address, password: password);
  }

  @override
  Future<void> confirmSignUp({required String email, required String code}) async {
    await _api.confirmSignUp(email: _email(email), code: _code(code));
  }

  @override
  Future<void> resendSignUpCode(String email) async {
    await _api.resendSignUpCode(_email(email));
  }

  @override
  Future<void> sendPasswordResetCode(String email) async {
    await _api.sendPasswordResetCode(_email(email));
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final address = _email(email);
    final digits = _code(code);
    _checkNewPassword(newPassword);
    _isResetting = true;
    try {
      await _api.resetPassword(email: address, code: digits, newPassword: newPassword);
    } finally {
      _isResetting = false;
      _observer.session = _api.currentSession;
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _checkNewPassword(newPassword);
    final user = _api.currentSession;
    final address = _api.email;
    if (user == null || address == null) throw const AuthFailedException(AuthFailure.unknown);
    if (currentPassword.isEmpty) throw const AuthFailedException(AuthFailure.invalidCredentials);
    await _reauthenticate(user, address, currentPassword);
    await _api.updatePassword(newPassword);
  }

  @override
  Future<void> signOut() async {
    if (_reauthenticating != null) _signedOutMeanwhile = true;
    await _api.signOut();
    // Not null: a sign-in while the server call waited has a session.
    _observer.session = _api.currentSession;
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
  }

  /// Signs [user] in again. Throws if the phone signed out or changed account
  /// while that waited, leaving no session the sign-in brought back.
  // shortcut: a sign-in that times out and is answered later can still restore
  // the session, as in signIn; closing that needs a cancellable request.
  Future<void> _reauthenticate(UserSession user, String address, String password) async {
    _reauthenticating = user;
    try {
      // Not this.signIn: it mails a code to an unconfirmed account.
      await _api.signIn(email: address, password: password);
      if (!_signedOutMeanwhile && _api.currentSession == user) return;
      // Another account that signed in meanwhile is left alone.
      if (_signedOutMeanwhile && _api.currentSession == user) await _api.signOut();
      _observer.session = _api.currentSession;
      throw const AuthFailedException(AuthFailure.unknown);
    } finally {
      _reauthenticating = null;
      _signedOutMeanwhile = false;
    }
  }

  /// Trimmed and lower-cased, so the account is one whatever the typing.
  String _email(String email) {
    if (!isEmailAddress(email)) throw const AuthFailedException(AuthFailure.invalidEmail);
    return email.trim().toLowerCase();
  }

  String _code(String code) {
    final digits = codeDigits(code);
    if (digits.length != codeLength) throw const AuthFailedException(AuthFailure.invalidCode);
    return digits;
  }

  void _checkNewPassword(String password) {
    if (password.length < minPasswordLength) {
      throw const AuthFailedException(AuthFailure.weakPassword);
    }
  }
}
