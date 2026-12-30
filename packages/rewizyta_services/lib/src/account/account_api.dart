import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';

/// The `export-account` and `delete-account` functions. Every call that fails throws
/// [AccountFailedException].
abstract interface class AccountApi() {
  /// The ZIP: the whole account, or one client's data with [clientId].
  Future<Uint8List> export({String? clientId});

  /// Deletes the signed-in account on the server. Needs a password sign-in from the last
  /// five minutes. Safe to repeat.
  Future<void> delete();
}
