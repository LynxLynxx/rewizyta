import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockFlutterSecureStorage() extends Mock implements FlutterSecureStorage;

/// A session whose access token expired an hour ago.
String _expiredSession() {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp = DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'access_token': '${part({'alg': 'HS256'})}.${part({'sub': 'user-1', 'exp': exp})}.sig',
    'refresh_token': 'refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'user': {
      'id': 'user-1',
      'app_metadata': <String, Object>{},
      'user_metadata': <String, Object>{},
      'aud': 'authenticated',
      'created_at': '2026-12-01T00:00:00Z',
    },
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SecureAuthStorage', () {
    late Map<String, String> keystore;
    const storage = SecureAuthStorage();

    setUp(() {
      keystore = {};
      FlutterSecureStorage.setMockInitialValues(keystore);
    });

    test('keeps the session in the keystore and removes it', () async {
      expect(await storage.hasAccessToken(), isFalse);

      await storage.persistSession('{"session":1}');

      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), '{"session":1}');
      expect(keystore, {SecureAuthStorage.sessionKey: '{"session":1}'});

      await storage.removePersistedSession();

      expect(await storage.hasAccessToken(), isFalse);
      expect(keystore, isEmpty);
    });

    test('a keystore failure never resets the stored values, the database key among them', () {
      expect(deviceStorage.aOptions.toMap()['resetOnError'], 'false');
      expect(deviceStorage.iOptions.toMap()['accessibility'], 'first_unlock_this_device');
    });

    test('keeps the PKCE code verifier in the keystore', () async {
      await storage.setItem(key: 'verifier', value: 'abc');
      expect(await storage.getItem(key: 'verifier'), 'abc');

      await storage.removeItem(key: 'verifier');
      expect(await storage.getItem(key: 'verifier'), isNull);
    });

    test('an unreadable keystore reads as no session, so the app still starts', () async {
      final broken = MockFlutterSecureStorage();
      when(() => broken.read(key: any(named: 'key'))).thenThrow(PlatformException(code: 'x'));
      final unreadable = SecureAuthStorage(broken);

      expect(await unreadable.hasAccessToken(), isFalse);
      expect(await unreadable.accessToken(), isNull);
      expect(await unreadable.getItem(key: 'verifier'), isNull);
    });

    test('bootstrap hands the same storage to the session and the PKCE verifier', () {
      expect(SecureAuthStorage.authOptions.localStorage, isA<SecureAuthStorage>());
      expect(SecureAuthStorage.authOptions.pkceAsyncStorage, isA<SecureAuthStorage>());
      expect(SecureAuthStorage.authOptions.detectSessionInUri, isFalse);
    });
  });

  test('an offline start with an expired token stays signed in', () async {
    final keystore = {SecureAuthStorage.sessionKey: _expiredSession()};
    FlutterSecureStorage.setMockInitialValues(keystore);
    // No network: every request fails before a response.
    final requests = <Uri>[];
    final offline = MockClient((request) {
      requests.add(request.url);
      throw http.ClientException('offline');
    });

    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'publishable-key',
      httpClient: offline,
      authOptions: SecureAuthStorage.authOptions,
    );
    addTearDown(() => Supabase.instance.dispose());
    final api = SupabaseAuthApi(Supabase.instance.client.auth);

    expect(api.currentSession, const UserSession(userId: 'user-1'));

    // The refresh supabase_flutter starts after initialize fails offline.
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(requests.single.path, '/auth/v1/token');
    expect(api.currentSession, const UserSession(userId: 'user-1'));
    expect(keystore, contains(SecureAuthStorage.sessionKey));
  });
}
