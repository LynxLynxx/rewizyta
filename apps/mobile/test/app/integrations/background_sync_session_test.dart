/// The task with the real Supabase client and container against a local server:
/// what a stop leaves of requests that are still out.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/background_sync.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A session as supabase_flutter stores it, of [userId], ending [left] from now.
Map<String, Object?> session(String userId, Duration left) {
  String part(Object json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp = DateTime.now().add(left).millisecondsSinceEpoch ~/ 1000;
  return {
    'access_token': '${part({'alg': 'HS256'})}.${part({'sub': userId, 'exp': exp})}.c2ln',
    'token_type': 'bearer',
    'refresh_token': 'refresh-$userId',
    'user': {
      'id': userId,
      'aud': 'authenticated',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
      'created_at': '2026-12-31T10:00:00Z',
    },
  };
}

/// The task may have dropped the connection by now.
Future<void> answer(HttpResponse response) async {
  try {
    await response.close();
  } on Object {
    // Nobody left to read it.
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  late HttpServer server;
  late List<String> requests;
  late Completer<HttpRequest> held;
  HttpOverrides? overrides;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    // The binding's own answers 400 to every request.
    overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    temp = Directory.systemTemp.createTempSync('rewizyta_background_session');
    messenger.setMockMethodCallHandler(pathProvider, (call) async => temp.path);
    IsolateNameServer.removePortNameMapping(appPortName);
    IsolateNameServer.removePortNameMapping(taskPortName);
    requests = [];
    held = Completer();
    // A test holds the first request; any after it fails at once, so a run that
    // goes on ends.
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) {
        requests.add(request.uri.path);
        if (!held.isCompleted) {
          held.complete(request);
        } else {
          request.response.statusCode = HttpStatus.internalServerError;
          unawaited(answer(request.response));
        }
      });
  });

  tearDown(() async {
    await Dependencies.instance.reset;
    await server.close(force: true);
    messenger.setMockMethodCallHandler(pathProvider, null);
    HttpOverrides.global = overrides;
    temp.deleteSync(recursive: true);
  });

  /// As the dispatcher builds it, with the local server as the backend.
  BackgroundSyncTask task() {
    final config = AppConfig(
      supabaseUrl: 'http://${server.address.host}:${server.port}',
      supabaseKey: 'sb_publishable_test',
      posthogApiKey: '',
      posthogHost: '',
    );
    return BackgroundSyncTask(
      initSupabase: () => Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseKey,
        authOptions: SecureAuthStorage.authOptions,
        debug: false,
      ),
      disposeSupabase: () => Supabase.instance.dispose(),
      initContainer: () => Dependencies.instance.init(config: config),
    );
  }

  Future<void> pause() => Future<void>.delayed(const Duration(milliseconds: 500));

  test('S180: a token refresh answered after a stop and a sign-out stores no session', () async {
    FlutterSecureStorage.setMockInitialValues({
      SecureAuthStorage.sessionKey: jsonEncode(session('user-a', const Duration(hours: -1))),
    });
    final background = task();
    final run = background.run();
    final refresh = await held.future;
    expect(refresh.uri.path, '/auth/v1/token');
    // The refresh starts during the start-up; the sync comes to wait for it.
    while (!Dependencies.instance.isInitialized ||
        !Dependencies.instance.get<SyncService>().status.isSyncing) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await pause();

    final stop = background.stop();
    await pause();
    // The app, gone on without the task, signs out.
    await const SecureAuthStorage().removePersistedSession();
    refresh.response
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({...session('user-a', const Duration(hours: 1)), 'expires_in': 3600}));
    unawaited(answer(refresh.response));
    await stop.timeout(const Duration(seconds: 20));
    await pause();

    expect(await const SecureAuthStorage().accessToken(), isNull);
    expect(requests, ['/auth/v1/token']);
    expect(await run, isTrue);
  });

  test('a stop does not wait for the answer to a request on the wire', () async {
    FlutterSecureStorage.setMockInitialValues({
      SecureAuthStorage.sessionKey: jsonEncode(session('user-a', const Duration(hours: 1))),
    });
    final background = task();
    final run = background.run();
    final request = await held.future;
    expect(request.uri.path, startsWith('/rest/v1/rpc/'));

    await background.stop().timeout(const Duration(seconds: 5));

    expect(Dependencies.instance.isInitialized, isFalse);
    expect(await run, isTrue);
    expect(requests, hasLength(1));
  });
}
