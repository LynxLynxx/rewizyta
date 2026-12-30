import 'dart:async';
import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `export-account` and `delete-account`. [FunctionsClient] is
/// `Supabase.instance.client.functions`, whose HTTP client adds the session's
/// token and refreshes it first when it has expired.
///
/// No error is kept, wrapped or logged: a `FunctionException` or a
/// `FormatException` carries the response body.
final class SupabaseAccountApi(final FunctionsClient _functions) implements AccountApi {
  static const timeout = Duration(seconds: 60);

  @override
  Future<Uint8List> export({String? clientId}) async {
    final data = await _invoke(
      'export-account',
      body: clientId == null ? null : {'client_id': clientId},
    );
    return data is Uint8List ? data : throw const AccountFailedException(AccountFailure.server);
  }

  @override
  Future<void> delete() async {
    // The phone is wiped after this returns, so only the answer sent after the commit counts.
    if (await _invoke('delete-account') case {'status': 'deleted'}) return;
    throw const AccountFailedException(AccountFailure.server);
  }

  Future<Object?> _invoke(String function, {Map<String, String>? body}) async {
    try {
      final response = await _functions.invoke(function, body: body).timeout(timeout);
      return response.data as Object?;
    } on FunctionsFetchException catch (error) {
      // No response. A failed token refresh before the request is in here too.
      throw AccountFailedException(switch (error.details) {
        AuthRetryableFetchException(statusCode: null) => AccountFailure.offline,
        AuthRetryableFetchException() => AccountFailure.server,
        AuthException() => AccountFailure.unauthorized,
        _ => AccountFailure.offline,
      });
    } on FunctionException catch (error) {
      throw AccountFailedException(switch ((error.status, error.details)) {
        (401, _) => AccountFailure.unauthorized,
        (403, {'error': 'reauthentication_required'}) => AccountFailure.reauthenticationRequired,
        (404, _) => AccountFailure.notFound,
        _ => AccountFailure.server,
      });
    } on FormatException {
      // A success whose body cannot be decoded.
      throw const AccountFailedException(AccountFailure.server);
    } on Exception {
      // A timeout or a connection dropped during the download.
      throw const AccountFailedException(AccountFailure.offline);
    }
  }
}
