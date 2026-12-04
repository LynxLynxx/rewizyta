import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rewizyta/app/integrations/supabase_sync_api.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<http.Request> requests;

  /// A real PostgREST client over a fake HTTP server that answers [respond].
  SupabaseSyncApi apiAnswering(Future<http.Response> Function(http.Request) respond) =>
      SupabaseSyncApi(
        PostgrestClient(
          'http://localhost/rest/v1',
          httpClient: MockClient((request) async {
            requests.add(request);
            final response = await respond(request);
            // postgrest reads the request back from the response.
            return http.Response(
              response.body,
              response.statusCode,
              headers: response.headers,
              request: request,
            );
          }),
        ),
      );

  http.Response json(Object body, {int status = 200}) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  Matcher failsWith(SyncFailure failure) =>
      throwsA(isA<SyncFailedException>().having((e) => e.failure, 'failure', failure));

  setUp(() => requests = []);

  group('push', () {
    test('posts the changes to sync_push and reads stale and rejected rows', () async {
      final api = apiAnswering(
        (_) async => json({
          'stale': {
            'clients': [
              {'id': 'c1', 'name': 'Jan Kowalski'},
            ],
          },
          'rejected': {
            'trades': [
              {'id': 't1', 'code': '23505', 'message': 'duplicate key'},
            ],
          },
        }),
      );

      final response = await api.push({
        'clients': [
          {'id': 'c1', 'name': 'Jan'},
        ],
      });

      final request = requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/rest/v1/rpc/sync_push');
      expect(jsonDecode(request.body), {
        'changes': {
          'clients': [
            {'id': 'c1', 'name': 'Jan'},
          ],
        },
      });
      expect(response.stale['clients']?.single['name'], 'Jan Kowalski');
      expect(response.rejected['trades']?.single.code, '23505');
    });
  });

  group('pull', () {
    test('sends a null since on the first pull', () async {
      final api = apiAnswering(
        (_) async => json({
          'server_now': '2026-12-03T10:00:00.123456+00:00',
          'changes': <String, dynamic>{},
        }),
      );

      final response = await api.pull(null);

      expect(requests.single.url.path, '/rest/v1/rpc/sync_pull');
      expect(jsonDecode(requests.single.body), {'since': null});
      expect(response.serverNow, DateTime.utc(2026, 12, 3, 10, 0, 0, 123, 456));
    });

    test('sends since as UTC ISO-8601 with the microseconds', () async {
      final api = apiAnswering((_) async => json({'server_now': '2026-12-03T10:00:00Z'}));

      await api.pull(DateTime.utc(2026, 12, 3, 9, 0, 0, 0, 123));

      expect(jsonDecode(requests.single.body), {'since': '2026-12-03T09:00:00.000123Z'});
    });
  });

  group('failures', () {
    test('an expired or missing JWT is unauthorized', () {
      final api = apiAnswering(
        (_) async => json({'code': 'PGRST303', 'message': 'JWT expired'}, status: 401),
      );

      expect(api.pull(null), failsWith(SyncFailure.unauthorized));
    });

    test('a role without the grant is unauthorized', () {
      final api = apiAnswering(
        (_) async => json({
          'code': '42501',
          'message': 'permission denied for function sync_pull',
        }, status: 403),
      );

      expect(api.pull(null), failsWith(SyncFailure.unauthorized));
    });

    test('a Postgres error or a gateway page is a server failure', () async {
      final postgres = apiAnswering(
        (_) async => json({'code': 'XX000', 'message': 'internal error'}, status: 500),
      );
      final gateway = apiAnswering((_) async => http.Response('<html>Bad gateway</html>', 502));

      await expectLater(postgres.push({}), failsWith(SyncFailure.server));
      await expectLater(gateway.push({}), failsWith(SyncFailure.server));
    });

    test('a body the sync cannot read is a server failure', () {
      final api = apiAnswering((_) async => json({'changes': <String, dynamic>{}}));

      expect(api.pull(null), failsWith(SyncFailure.server));
    });

    test('no connection, like a timeout, is offline', () {
      final api = apiAnswering((_) async => throw const SocketException('Failed host lookup'));

      expect(api.push({}), failsWith(SyncFailure.offline));
    });

    test('a token refresh that gets no answer is offline, one refused is unauthorized', () async {
      final offline = apiAnswering(
        (_) async => throw AuthRetryableFetchException(message: 'SocketException'),
      );
      final refused = apiAnswering(
        (_) async => throw const AuthApiException('Invalid Refresh Token', statusCode: '400'),
      );
      final unavailable = apiAnswering(
        (_) async => throw AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502'),
      );

      await expectLater(offline.pull(null), failsWith(SyncFailure.offline));
      await expectLater(refused.pull(null), failsWith(SyncFailure.unauthorized));
      await expectLater(unavailable.pull(null), failsWith(SyncFailure.server));
    });
  });
}
