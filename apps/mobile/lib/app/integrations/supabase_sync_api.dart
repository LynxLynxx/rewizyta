import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `sync_push` and `sync_pull` through PostgREST. [PostgrestClient] is
/// `Supabase.instance.client.rest`, whose HTTP client adds the session's
/// token and refreshes it first when it has expired.
final class SupabaseSyncApi(final PostgrestClient _rest) implements SyncApi {
  /// An RPC is a POST, which postgrest never retries and nothing times out;
  /// a hung call would hold the sync's single run. Generous for a first pull.
  static const timeout = Duration(seconds: 60);

  @override
  Future<SyncPushResponse> push(Map<String, List<Map<String, dynamic>>> changes) async =>
      SyncPushResponse.fromJson(await _call('sync_push', {'changes': changes}));

  @override
  Future<SyncPullResponse> pull(DateTime? since) async => SyncPullResponse.fromJson(
    await _call('sync_pull', {'since': since?.toUtc().toIso8601String()}),
  );

  Future<Object?> _call(String function, Map<String, Object?> params) async {
    try {
      return await _rest.rpc<Object?>(function, params: params).timeout(timeout);
    } on PostgrestException catch (error) {
      throw SyncFailedException(syncFailure(error));
    } on AuthException catch (error) {
      // The token refresh before the request: no answer at all is offline,
      // a refused refresh token is a session the server ended.
      throw SyncFailedException(switch (error) {
        AuthRetryableFetchException(statusCode: null) => SyncFailure.offline,
        AuthRetryableFetchException() => SyncFailure.server,
        _ => SyncFailure.unauthorized,
      });
    } on Exception {
      // A timeout, a socket or TLS error, a dropped connection: the request
      // got no answer.
      throw const SyncFailedException(SyncFailure.offline);
    }
  }
}

/// PostgREST's answer as the failure the sync records. `code` is the
/// Postgres or PostgREST error code from the body, or the HTTP status when
/// the body is not PostgREST's.
@visibleForTesting
SyncFailure syncFailure(PostgrestException error) => switch (error.code) {
  // No or a bad JWT (PGRST3xx), or a role without the grant (anon).
  '401' || '403' || '42501' => SyncFailure.unauthorized,
  final code? when code.startsWith('PGRST3') => SyncFailure.unauthorized,
  _ => SyncFailure.server,
};
