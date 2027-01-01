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

  const code = ' rewi-abcd 1234 ';

  http.Response redeemed(Object? paidUntil, {String status = 'redeemed'}) =>
      answer(jsonEncode({'status': status, 'paid_until': paidUntil}));

  test('S255: redeemPromo posts the code as typed and returns the UTC date', () async {
    final api = apiAnswering((_) async => redeemed('2027-03-31'));

    expect(await api.redeemPromo(code), DateTime.utc(2027, 3, 31));

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/functions/v1/redeem-promo');
    expect(jsonDecode(request.body), {'code': code});
  });

  test('S255: a success without a readable paid_until is a server failure', () async {
    for (final response in [
      answer('{"status": "redeemed"}'),
      redeemed(null),
      redeemed(20270331),
      redeemed(''),
      redeemed('31.03.2027'),
      redeemed('2027-3-31'),
      redeemed('2027-03-31T00:00:00Z'),
      redeemed('2027-13-01'),
      redeemed('2027-02-30'),
      redeemed('2027-03-31', status: 'pending'),
      answer('redeemed', type: 'text/plain'),
    ]) {
      final api = apiAnswering((_) async => response);

      await expectLater(api.redeemPromo(code), failsWith(AccountFailure.server));
    }
  });

  group('S256: redeemPromo failures', () {
    /// An answer that echoes the code, which must not reach the exception.
    http.Response refused(int status, String error) =>
        answer(jsonEncode({'error': error, 'code': code}), status: status);

    for (final (status, error, refusal) in [
      (404, 'unknown_code', PromoRefusal.unknownCode),
      (409, 'code_used', PromoRefusal.codeUsed),
      (409, 'unconfirmed', PromoRefusal.unconfirmed),
      (409, 'account_redeemed', PromoRefusal.accountRedeemed),
      (429, 'rate_limited', PromoRefusal.rateLimited),
    ]) {
      test('$status $error is ${refusal.name}', () async {
        final api = apiAnswering((_) async => refused(status, error));

        await expectLater(
          api.redeemPromo(code),
          throwsA(
            isA<PromoRefusedException>()
                .having((e) => e.refusal, 'refusal', refusal)
                .having((e) => '$e', 'toString', 'PromoRefusedException($refusal)'),
          ),
        );
      });
    }

    for (final (status, error, failure) in [
      (404, 'not_found', AccountFailure.notFound),
      (401, 'unauthorized', AccountFailure.unauthorized),
      (409, 'conflict', AccountFailure.server),
      (429, 'too_many', AccountFailure.server),
      (400, 'invalid_request', AccountFailure.server),
      (500, 'server_error', AccountFailure.server),
    ]) {
      test('$status $error is ${failure.name}', () async {
        final api = apiAnswering((_) async => refused(status, error));

        await expectLater(api.redeemPromo(code), failsWith(failure));
      });
    }

    test('no connection is offline', () async {
      final api = apiAnswering((_) async => throw const SocketException('Failed host lookup'));

      await expectLater(api.redeemPromo(code), failsWith(AccountFailure.offline));
    });

    test('a refusal answered to the export or the deletion is not one', () async {
      await expectBothFail((_) async => refused(404, 'unknown_code'), AccountFailure.notFound);
      await expectBothFail((_) async => refused(409, 'code_used'), AccountFailure.server);
      await expectBothFail((_) async => refused(429, 'rate_limited'), AccountFailure.server);
    });
  });
}
