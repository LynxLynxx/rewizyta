import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/auth/auth_api.dart';
import 'package:rewizyta_services/src/auth/auth_service.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';
import 'package:rewizyta_services/src/reporting/reporting_service.dart';

final class AuthServiceImpl(
  final AuthApi _api,
  final UserSessionObserver _observer,
  final ReportingService _reporting, {
  required Future<void> Function() clearExports,
}) implements AuthService {
  final Future<void> Function() _clearExports = clearExports;

  StreamSubscription<UserSession?>? _subscription;

  /// True while a reset runs: the recovery session that checking the code
  /// creates stays out of the observer until the new password is saved.
  bool _isResetting = false;

  /// The clean-up started when the latest session ended.
  Future<void>? _cleanUp;

  /// The account changePassword is signing in again, or null.
  UserSession? _reauthenticating;

  /// True when this phone signed out during that sign-in. The sign-in still
  /// saves its session, which must stay out of the observer.
  bool _signedOutMeanwhile = false;

  /// The latest sign-in of changePassword. Every other call that opens a
  /// session waits for it, or its answer would swallow or end that session.
  Future<void>? _reauthentication;

  /// Ends when the latest [holdSession] does; null when nothing is held.
  Future<void>? _hold;

  @override
  void init() {
    _session = _api.currentSession;
    _subscription = _api.watchSession().listen((session) {
      if (_isResetting || (_signedOutMeanwhile && session == _reauthenticating)) return;
      _session = session;
    });
  }

  /// The one writer of the observer. A session that ends, by [signOut] or by
  /// the server, takes the exported files with it at that moment: a clean-up
  /// any later could delete what the next session exported.
  set _session(UserSession? value) {
    final ended = _observer.session != null && value == null;
    _observer.session = value;
    if (ended) _cleanUp = _clearAfterSessionEnd();
  }

  Future<void> _clearAfterSessionEnd() async {
    try {
      await _clearExports();
    } on Object catch (error, st) {
      unawaited(_reporting.recordError(error, st, reason: 'clear exports after a session ended'));
    }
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
    await _afterPending();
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
    final address = _email(email);
    final digits = _code(code);
    await _afterPending();
    await _api.confirmSignUp(email: address, code: digits);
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
    await _afterPending();
    _isResetting = true;
    try {
      await _api.resetPassword(email: address, code: digits, newPassword: newPassword);
    } finally {
      _isResetting = false;
      _session = _api.currentSession;
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _checkNewPassword(newPassword);
    await reauthenticate(currentPassword);
    await _api.updatePassword(newPassword);
  }

  @override
  Future<void> reauthenticate(String password) async {
    // Only when held: without one the flags below are set at once, so a
    // sign-out right after this call is seen.
    while (_hold != null) {
      await _hold;
    }
    final user = _api.currentSession;
    final address = _api.email;
    if (user == null || address == null) throw const AuthFailedException(AuthFailure.unknown);
    if (password.isEmpty) throw const AuthFailedException(AuthFailure.invalidCredentials);
    await (_reauthentication = _reauthenticate(user, address, password));
  }

  @override
  Future<T> holdSession<T>(Future<T> Function() action) {
    final previous = _hold;
    final result = previous == null ? action() : previous.then((_) => action());
    late final Future<void> done;
    done = result.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      if (identical(_hold, done)) _hold = null;
    });
    _hold = done;
    return result;
  }

  @override
  Future<void> signOut() async {
    if (_reauthenticating != null) _signedOutMeanwhile = true;
    while (_hold != null) {
      await _hold;
    }
    // Again: a re-authentication queued behind the same hold has started by now.
    if (_reauthenticating != null) _signedOutMeanwhile = true;
    final hadSession = _observer.session != null;
    await _api.signOut();
    // Not null: a sign-in while the server call waited has a session.
    _session = _api.currentSession;
    // With a session, the clean-up started when it ended, which is before the
    // server answered: the stream reports the sign-out first.
    if (hadSession) {
      await _cleanUp;
    } else {
      await _clearAfterSessionEnd();
    }
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
  }

  /// Waits for the re-authentication and the hold in progress; their failures
  /// belong to their callers, not to the one waiting here.
  Future<void> _afterPending() async {
    // Again after each wait: a re-authentication queued behind the same hold
    // has started by then.
    Future<void>? waited;
    do {
      waited = _reauthentication;
      await waited?.then((_) {}, onError: (Object _) {});
      while (_hold != null) {
        await _hold;
      }
    } while (!identical(waited, _reauthentication));
  }

  /// Signs [user] in again. Throws if the phone signed out while that waited,
  /// ending the session the sign-in brought back.
  // shortcut: as in signIn, an answer after the timeout is not covered; that
  // needs a cancellable request.
  Future<void> _reauthenticate(UserSession user, String address, String password) async {
    _reauthenticating = user;
    try {
      // Not this.signIn: it mails a code to an unconfirmed account.
      await _api.signIn(email: address, password: password);
      if (!_signedOutMeanwhile && _api.currentSession == user) return;
      if (_signedOutMeanwhile) await _api.signOut();
      _session = _api.currentSession;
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
