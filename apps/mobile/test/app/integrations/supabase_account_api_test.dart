import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rewizyta/app/integrations/supabase_account_api.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late List<http.Request> requests;

  /// A real functions client over a fake HTTP server that answers [respond].
  SupabaseAccountApi apiAnswering(Future<http.Response> Function(http.Request) respond) {
    final functions = FunctionsClient(
      'http://localhost/functions/v1',
      {},
      httpClient: MockClient((request) {
        requests.add(request);
        return respond(request);
      }),
    );
    addTearDown(functions.dispose);
    return SupabaseAccountApi(functions);
  }

  http.Response answer(String body, {int status = 200, String type = 'application/json'}) =>
      http.Response(body, status, headers: {'content-type': type});

  http.Response zip() => http.Response.bytes(
    [80, 75, 3, 4, 255],
    200,
    headers: {'content-type': 'application/octet-stream'},
  );

  Matcher failsWith(AccountFailure failure) => throwsA(
    isA<AccountFailedException>()
        .having((e) => e.failure, 'failure', failure)
        // Nothing of the answer travels with the exception.
        .having((e) => '$e', 'toString', 'AccountFailedException($failure)'),
  );

  Future<void> expectBothFail(
    Future<http.Response> Function(http.Request) respond,
    AccountFailure failure,
  ) async {
    final api = apiAnswering(respond);
    await expectLater(api.export(), failsWith(failure));
    await expectLater(api.delete(), failsWith(failure));
  }

  setUp(() => requests = []);

  test('S92: export returns the bytes and sends no body', () async {
    final api = apiAnswering((_) async => zip());

    expect(await api.export(), [80, 75, 3, 4, 255]);

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/functions/v1/export-account');
    expect(request.bodyBytes, isEmpty);
  });

  test('S92: export of one client sends its id', () async {
    final api = apiAnswering((_) async => zip());

    await api.export(clientId: 'c1');

    expect(jsonDecode(requests.single.body), {'client_id': 'c1'});
  });

  test('S92: delete posts to delete-account with no body', () async {
    final api = apiAnswering((_) async => answer('{"status": "deleted"}'));

    await api.delete();

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/functions/v1/delete-account');
    expect(request.bodyBytes, isEmpty);
  });

  group('S92: failures', () {
    test('a delete success that does not say deleted is a server failure', () async {
      for (final response in [
        answer('{}'),
        answer('{"status": "pending"}'),
        answer('deleted', type: 'text/plain'),
        zip(),
      ]) {
        final api = apiAnswering((_) async => response);

        await expectLater(api.delete(), failsWith(AccountFailure.server));
      }
    });

    test('no answer is offline', () async {
      await expectBothFail(
        (_) async => throw const SocketException('Failed host lookup'),
        AccountFailure.offline,
      );
    });

    test('a connection dropped during the download is offline', () async {
      final functions = FunctionsClient(
        'http://localhost/functions/v1',
        {},
        httpClient: MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.error(http.ClientException('Connection closed')),
            200,
            headers: {'content-type': 'application/octet-stream'},
          ),
        ),
      );
      addTearDown(functions.dispose);

      await expectLater(
        SupabaseAccountApi(functions).export(),
        failsWith(AccountFailure.offline),
      );
    });

    test('a call without an answer for 60 seconds is offline', () {
      final api = apiAnswering((_) => Completer<http.Response>().future);

      fakeAsync((async) {
        AccountFailure? failure;
        unawaited(
          api.export().then<void>(
            (_) {},
            onError: (Object error) => failure = (error as AccountFailedException).failure,
          ),
        );

        async.elapse(const Duration(seconds: 59));
        expect(failure, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(failure, AccountFailure.offline);
      });
    });

    test('a token refresh without an answer is offline', () async {
      await expectBothFail(
        (_) async => throw AuthRetryableFetchException(message: 'SocketException'),
        AccountFailure.offline,
      );
    });

    test('a refused token refresh is unauthorized', () async {
      await expectBothFail(
        (_) async => throw const AuthApiException('Invalid Refresh Token', statusCode: '400'),
        AccountFailure.unauthorized,
      );
    });

    test('a token refresh the auth server fails is a server failure', () async {
      await expectBothFail(
        (_) async => throw AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502'),
        AccountFailure.server,
      );
    });

    for (final (status, body, failure) in [
      (401, '{"error": "unauthorized"}', AccountFailure.unauthorized),
      (403, '{"error": "reauthentication_required"}', AccountFailure.reauthenticationRequired),
      (403, '{"error": "forbidden"}', AccountFailure.server),
      (404, '{"error": "not_found"}', AccountFailure.notFound),
      (400, '{"error": "invalid_request"}', AccountFailure.server),
      (500, '{"error": "server_error"}', AccountFailure.server),
    ]) {
      test('$status $body is ${failure.name}', () async {
        await expectBothFail((_) async => answer(body, status: status), failure);
      });
    }

    test('a success that is not bytes is a server failure', () async {
      for (final response in [
        answer('{"name": "Jan"}'),
        answer('not json {'),
        answer('<html></html>', type: 'text/html'),
      ]) {
        final api = apiAnswering((_) async => response);

        await expectLater(api.export(), failsWith(AccountFailure.server));
      }
    });
  });
}
