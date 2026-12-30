import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';

/// The `export-account`, `delete-account` and `redeem-promo` functions. Every call that
/// fails throws [AccountFailedException], a refused promo code aside.
abstract interface class AccountApi() {
  /// The ZIP: the whole account, or one client's data with [clientId].
  Future<Uint8List> export({String? clientId});

  /// Deletes the signed-in account on the server. Needs a password sign-in from the last
  /// five minutes. Safe to repeat.
  Future<void> delete();

  /// Pays the waitlist [code], as typed, out to the signed-in account and returns the date
  /// (UTC midnight) until which reminders are paid. Throws [PromoRefusedException] when the
  /// server refuses the code. Safe to repeat.
  Future<DateTime> redeemPromo(String code);
}
