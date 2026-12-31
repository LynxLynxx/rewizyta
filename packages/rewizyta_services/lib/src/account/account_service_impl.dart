import 'dart:async';
import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/account/account_api.dart';
import 'package:rewizyta_services/src/account/account_service.dart';
import 'package:rewizyta_services/src/analytics/analytics_consent_service.dart';
import 'package:rewizyta_services/src/auth/auth_service.dart';
import 'package:rewizyta_services/src/sync/sync_service.dart';

final class AccountServiceImpl(
  final AccountApi _api,
  final SyncService _sync,
  final SyncRepository _outbox,
  final AuthService _auth,
  final AnalyticsConsentService _analytics, {
  required Future<void> Function() clearExports,
}) implements AccountService {
  final Future<void> Function() _clearExports = clearExports;

  /// The account and password of the last attempt with an unknown outcome.
  /// In memory only, never logged.
  ({String userId, String password})? _unconfirmed;

  @override
  Future<Uint8List> fetchExport({String? clientId, bool ignoreUnsent = false}) async {
    await _sync.sync();
    // The outbox itself: SyncStatus.pendingCount follows a stream and can lag.
    final (:count, lastId: _) = await _outbox.watchOutbox().first;
    if (count > 0 && !ignoreUnsent) throw UnsentChangesException(count);
    return await _api.export(clientId: clientId);
  }

  @override
  Future<DateTime> redeemPromo(String code) async {
    // A profile edit that still waits gets the same `updated_at` on both sides once it is
    // pushed, and the pull would then skip the new `paid_until`. So push it before the call.
    await _sync.sync();
    final paidUntil = await _api.redeemPromo(code);
    unawaited(_sync.sync());
    return paidUntil;
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    final userId = _auth.session?.userId;
    if (userId == null || _auth.email == null) {
      throw const AccountFailedException(AccountFailure.unauthorized);
    }
    final wasSent = await _sync.isDeletionSent();
    _ensureSession(userId);
    try {
      await _auth.reauthenticate(password);
    } on AuthFailedException catch (error) {
      // A deleted account refuses the password it took for the deletion.
      final isGone =
          wasSent &&
          error.failure == AuthFailure.invalidCredentials &&
          _unconfirmed == (userId: userId, password: password) &&
          (_auth.session?.userId ?? userId) == userId;
      if (!isGone) rethrow;
      return await _finishDeletion();
    }
    _ensureSession(userId);
    // PostHog deletes only what it received before the deletion.
    final switchedOff = _analytics.consent == AnalyticsConsent.granted;
    if (switchedOff) {
      try {
        await _analytics.setGranted(granted: false);
      } on Object {
        // The adapter is off even when the answer was not stored.
        await _restoreAnalytics(userId);
        rethrow;
      }
    }
    // Nothing to restore here: the answer can only be given for a signed-in account.
    _ensureSession(userId);
    // No await since the check. Held, so no sign-out wipes the phone while the
    // outcome is open or before a refusal has removed the marker.
    await _auth.holdSession(
      () => _sendDeletion(userId, password, wasSent: wasSent, switchedOff: switchedOff),
    );
    // Outside the hold: signOut waits for it.
    await _finishDeletion();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _auth.changePassword(currentPassword: currentPassword, newPassword: newPassword);
    } on AuthFailedException catch (error) {
      if (error.failure == AuthFailure.passwordUnconfirmed) await _dropAttempt();
      rethrow;
    }
    await _dropAttempt();
  }

  /// Completes only when the account is gone.
  Future<void> _sendDeletion(
    String userId,
    String password, {
    required bool wasSent,
    required bool switchedOff,
  }) async {
    var isSent = false;
    try {
      await _sync.sendDeletion(() {
        isSent = true;
        return _api.delete();
      });
    } on Object catch (error) {
      // Not sent: the marker could not be stored, or the session changed.
      if (!isSent) {
        if (switchedOff) await _restoreAnalytics(userId);
        rethrow;
      }
      switch (error is AccountFailedException ? error.failure : null) {
        // The server no longer knows the user an earlier request deleted.
        case AccountFailure.unauthorized when wasSent:
          return;
        case AccountFailure.unauthorized ||
            AccountFailure.reauthenticationRequired ||
            AccountFailure.notFound:
          await _dropAttempt();
          if (switchedOff) await _restoreAnalytics(userId);
          rethrow;
        case AccountFailure.offline || AccountFailure.server || null:
          _unconfirmed = (userId: userId, password: password);
          throw const DeletionUnconfirmedException();
      }
    }
  }

  Future<void> _finishDeletion() async {
    _unconfirmed = null;
    await _auth.signOut();
    await _sync.wipeDeletedAccount();
    try {
      await _clearExports();
    } on Object {
      // The account is gone all the same; the next app start clears them.
    }
  }

  /// The server still has the account: no attempt is waiting for an answer.
  Future<void> _dropAttempt() async {
    _unconfirmed = null;
    try {
      await _sync.forgetDeletion();
    } on Object {
      // Must not replace the caller's outcome.
    }
  }

  /// `setGranted` answers for whoever is signed in, so only for [userId].
  Future<void> _restoreAnalytics(String userId) async {
    if (_auth.session?.userId != userId) return;
    try {
      await _analytics.setGranted(granted: true);
    } on Object {
      // Must not replace the failure being thrown; the user can switch it on again.
    }
  }

  void _ensureSession(String userId) {
    if (_auth.session?.userId != userId) {
      throw const AccountFailedException(AccountFailure.unauthorized);
    }
  }
}
