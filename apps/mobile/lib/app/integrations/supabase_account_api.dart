import 'dart:async';
import 'dart:typed_data';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `export-account`, `delete-account` and `redeem-promo`. [FunctionsClient] is
/// `Supabase.instance.client.functions`, whose HTTP client adds the session's
/// token and refreshes it first when it has expired.
///
/// No error is kept, wrapped or logged: a `FunctionException` or a
/// `FormatException` carries the response body.
final class SupabaseAccountApi(final FunctionsClient _functions) implements AccountApi {
  static const timeout = Duration(seconds: 60);
  static const _redeemFunction = 'redeem-promo';
  static final _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}$');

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

  @override
  Future<DateTime> redeemPromo(String code) async {
    final data = await _invoke(_redeemFunction, body: {'code': code});
    if (data
        case {
          'status': 'redeemed',
          'paid_until': final String day,
        }
        when _isoDay.hasMatch(day)) {
      final date = DateTime.parse('${day}T00:00:00Z');
      // parse rolls 30 February over into March.
      if (date.toIso8601String().startsWith(day)) return date;
    }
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
      // Only redeem-promo refuses a code: the same answer elsewhere is a plain failure.
      if (function == _redeemFunction) {
        final refusal = switch ((error.status, error.details)) {
          (404, {'error': 'unknown_code'}) => PromoRefusal.unknownCode,
          (409, {'error': 'code_used'}) => PromoRefusal.codeUsed,
          (409, {'error': 'unconfirmed'}) => PromoRefusal.unconfirmed,
          (409, {'error': 'account_redeemed'}) => PromoRefusal.accountRedeemed,
          (429, {'error': 'rate_limited'}) => PromoRefusal.rateLimited,
          _ => null,
        };
        if (refusal != null) throw PromoRefusedException(refusal);
      }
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
