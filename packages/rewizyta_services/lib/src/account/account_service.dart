import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';

/// The signed-in account's data on the server.
abstract interface class AccountService() {
  /// Sends the unsent changes, then fetches the ZIP, which is the server's copy. Throws
  /// [UnsentChangesException] when some could not be sent, unless [ignoreUnsent].
  Future<Uint8List> fetchExport({String? clientId, bool ignoreUnsent = false});

  /// Redeems the waitlist [code], as typed, and returns the date (UTC midnight) until which
  /// reminders are paid. Throws [PromoRefusedException] when the server refuses the code and
  /// [AccountFailedException] for everything else. Unsent changes do not stop it.
  Future<DateTime> redeemPromo(String code);
}
