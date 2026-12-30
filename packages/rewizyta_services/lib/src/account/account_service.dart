import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';

/// The signed-in account's data on the server.
abstract interface class AccountService() {
  /// Sends the unsent changes, then fetches the ZIP, which is the server's copy. Throws
  /// [UnsentChangesException] when some could not be sent, unless [ignoreUnsent].
  Future<Uint8List> fetchExport({String? clientId, bool ignoreUnsent = false});
}
