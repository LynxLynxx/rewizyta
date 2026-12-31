import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/account/account_api.dart';

/// A build without a backend: there is no server to ask.
final class const NoopAccountApi() implements AccountApi {
  @override
  Future<Uint8List> export({String? clientId}) async =>
      throw const AccountFailedException(AccountFailure.offline);

  @override
  Future<void> delete() async => throw const AccountFailedException(AccountFailure.offline);

  @override
  Future<DateTime> redeemPromo(String code) async =>
      throw const AccountFailedException(AccountFailure.offline);
}
