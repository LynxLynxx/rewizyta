import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';

/// The signed-in account's data on the server.
abstract interface class AccountService() {
  /// Sends the unsent changes, then fetches the ZIP, which is the server's copy. Throws
  /// [UnsentChangesException] when some could not be sent, unless [ignoreUnsent].
  Future<Uint8List> fetchExport({String? clientId, bool ignoreUnsent = false});

  /// Redeems the waitlist [code], as typed, and returns the date (UTC midnight) until which
  /// reminders are paid. Throws [PromoRefusedException] when the server refuses the code and
  /// [AccountFailedException] for everything else. Unsent changes do not stop it, but no
  /// connection does: then, or when the sync before the call takes too long, the code is
  /// not sent and the failure is [AccountFailure.offline].
  Future<DateTime> redeemPromo(String code);

  /// Deletes the signed-in account after checking [password], then signs out and
  /// wipes the phone. Completes normally only when the account is gone, also when
  /// the wipe has to wait for the next start. Throws [AuthFailedException] when
  /// the password could not be checked, [AccountFailedException] when the server
  /// refused, [DeletionUnconfirmedException] when the request was sent and its
  /// outcome is not known.
  Future<void> deleteAccount({required String password});

  /// `AuthService.changePassword`, for a screen that must not know about a
  /// pending deletion.
  Future<void> changePassword({required String currentPassword, required String newPassword});
}
