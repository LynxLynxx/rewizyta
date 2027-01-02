// The mailed codes through the app's real AuthService against a local Supabase
// Auth, read from the local mail catcher (Mailpit). Opt-in like
// sync_round_trip_test.dart: `supabase start && supabase db reset`, then
// `melos run test:integration`. CI: .github/workflows/integration.yml.
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, AuthException, AuthFlowType, SupabaseClient;

// No defaults: the values come from the running stack, never from the repo.
const _url = String.fromEnvironment('SUPABASE_URL');
const _publishable = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _serviceRole = String.fromEnvironment('SUPABASE_SERVICE_ROLE_KEY');
const _mailUrl = String.fromEnvironment('MAIL_URL');
const _password = 'harness-Passw0rd!';
const _newPassword = 'harness-N3w-Passw0rd!';

/// What the server answers when another phone, signed in before a password
/// change, refreshes its session: 'kept', or the error code.
const _otherPhoneRefresh = 'refresh_token_not_found';

/// A new address per test and run, so no `supabase db reset` between runs.
String _address(String id) =>
    'auth-$id-${DateTime.now().microsecondsSinceEpoch}@example.com'.toLowerCase();

/// `max_frequency = "1s"` in supabase/config.toml: a second mail to an address
/// asked for sooner is refused.
Future<void> _mailCooldown() => Future<void>.delayed(const Duration(milliseconds: 1100));

typedef _Phone = ({SupabaseClient client, AuthService auth});

/// The app's auth wiring on its own client, as on a fresh phone.
_Phone _phone() {
  final client = SupabaseClient(
    _url,
    _publishable,
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
  );
  final observer = UserSessionObserverImpl();
  final auth = AuthServiceImpl(
    SupabaseAuthApi(client.auth),
    observer,
    const NoopReportingService(),
    clearExports: () async {},
  )..init();
  addTearDown(() async {
    await auth.dispose();
    await observer.dispose();
    await client.dispose();
  });
  return (client: client, auth: auth);
}

Future<UserSession> _signedIn(AuthService auth) async {
  final session = await auth
      .watchSession()
      .firstWhere((session) => session != null)
      .timeout(const Duration(seconds: 15));
  return session!;
}

/// The id the server holds for [email], asked with the service role.
Future<String> _userId(String email) async {
  final admin = SupabaseClient(
    _url,
    _serviceRole,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  try {
    // Accounts pile up across runs, so every page is searched.
    for (var page = 1; ; page++) {
      final users = await admin.auth.admin.listUsers(page: page, perPage: 100);
      if (users.isEmpty) fail('no account for $email');
      for (final user in users) {
        if (user.email == email) return user.id;
      }
    }
  } finally {
    await admin.dispose();
  }
}

Future<Map<String, dynamic>> _mailApi(String path, [Map<String, String>? query]) async {
  final uri = Uri.parse(_mailUrl).replace(path: path, queryParameters: query);
  final response = await http.get(uri);
  if (response.statusCode != 200) fail('mail catcher ${response.statusCode} on $uri');
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}

/// Waits for the [n]-th oldest mail to [address] and returns the code in it.
Future<String> _mailedCode(String address, int n) async {
  final end = DateTime.now().add(const Duration(seconds: 15));
  while (true) {
    final found = await _mailApi('/api/v1/search', {'query': 'to:"$address"'});
    final mails = (found['messages'] as List).cast<Map<String, dynamic>>();
    if (mails.length >= n) {
      DateTime created(Map<String, dynamic> mail) => DateTime.parse(mail['Created'] as String);
      mails.sort((a, b) => created(a).compareTo(created(b)));
      final mail = await _mailApi('/api/v1/message/${mails[n - 1]['ID']}');
      // Between tags: the style colours are six hex characters too.
      final codes = RegExp(r'>\s*(\d{6})\s*<').allMatches(mail['HTML'] as String);
      expect(codes, hasLength(1), reason: 'codes in mail $n to $address');
      return codes.single[1]!;
    }
    if (DateTime.now().isAfter(end)) {
      throw TimeoutException('mail $n to $address: only ${mails.length} arrived');
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

/// Signs up and confirms [email] (mail 1), leaving the phone signed out.
Future<void> _confirmedAccount(AuthService auth, String email) async {
  await auth.signUp(email: email, password: _password);
  await auth.confirmSignUp(email: email, code: await _mailedCode(email, 1));
  await _signedIn(auth);
  await auth.signOut();
  expect(auth.session, isNull);
}

Matcher _throwsAuth(AuthFailure failure) =>
    throwsA(isA<AuthFailedException>().having((e) => e.failure, 'failure', failure));

void main() {
  setUpAll(() {
    final missing = {
      'SUPABASE_URL': _url,
      'SUPABASE_PUBLISHABLE_KEY': _publishable,
      'SUPABASE_SERVICE_ROLE_KEY': _serviceRole,
      'MAIL_URL': _mailUrl,
    }.entries.where((define) => define.value.isEmpty).map((define) => define.key);
    if (missing.isNotEmpty) {
      fail(
        'Missing --dart-define ${missing.join(', ')}. Start the local stack '
        '(supabase start && supabase db reset) and run `melos run test:integration`.',
      );
    }
    HttpOverrides.global = null;
  });

  test('S27 sign-up confirmed with the mailed code opens a session', () async {
    final (client: _, :auth) = _phone();
    final email = _address('s27');
    await auth.signUp(email: email, password: _password);
    await auth.confirmSignUp(email: email, code: await _mailedCode(email, 1));
    expect((await _signedIn(auth)).userId, await _userId(email));
  });

  test('S28 a wrong code opens no session and leaves the right one valid', () async {
    final (:client, :auth) = _phone();
    final email = _address('s28');
    await auth.signUp(email: email, password: _password);
    final code = await _mailedCode(email, 1);
    final wrong = '${code.substring(0, 5)}${(int.parse(code[5]) + 1) % 10}';

    await expectLater(
      auth.confirmSignUp(email: email, code: wrong),
      _throwsAuth(AuthFailure.invalidCode),
    );
    // The client's own session too: the service's is stream-fed and may lag.
    expect(client.auth.currentSession, isNull);
    expect(auth.session, isNull);

    await auth.confirmSignUp(email: email, code: code);
    expect((await _signedIn(auth)).userId, await _userId(email));
  });

  test('S29 sign-in before confirming mails a new code that confirms', () async {
    final (client: _, :auth) = _phone();
    final email = _address('s29');
    await auth.signUp(email: email, password: _password);
    await _mailedCode(email, 1);
    await _mailCooldown();

    await expectLater(
      auth.signIn(email: email, password: _password),
      _throwsAuth(AuthFailure.emailNotConfirmed),
    );
    await auth.confirmSignUp(email: email, code: await _mailedCode(email, 2));
    expect((await _signedIn(auth)).userId, await _userId(email));
  });

  test('S30 password reset with the mailed code replaces the password', () async {
    final (client: _, :auth) = _phone();
    final email = _address('s30');
    await _confirmedAccount(auth, email);
    final userId = await _userId(email);
    await _mailCooldown();

    await auth.sendPasswordResetCode(email);
    await auth.resetPassword(
      email: email,
      code: await _mailedCode(email, 2),
      newPassword: _newPassword,
    );
    expect(auth.session?.userId, userId);

    await auth.signOut();
    expect(auth.session, isNull);
    await auth.signIn(email: email, password: _newPassword);
    expect((await _signedIn(auth)).userId, userId);

    await auth.signOut();
    await expectLater(
      auth.signIn(email: email, password: _password),
      _throwsAuth(AuthFailure.invalidCredentials),
    );
  });

  test('S31 sign-up with a confirmed address is refused as taken', () async {
    final (client: _, :auth) = _phone();
    final email = _address('s31');
    await _confirmedAccount(auth, email);
    await _mailCooldown();

    await expectLater(
      auth.signUp(email: email, password: _password),
      _throwsAuth(AuthFailure.emailTaken),
    );
  });

  test('S312 a password change replaces the password; another phone refreshes', () async {
    final (:client, :auth) = _phone();
    final other = _phone();
    final email = _address('s312');
    await _confirmedAccount(auth, email);
    final userId = await _userId(email);
    await other.auth.signIn(email: email, password: _password);
    await _signedIn(other.auth);
    await auth.signIn(email: email, password: _password);
    await _signedIn(auth);
    expect(auth.email, email);

    final seen = <String?>[];
    final subscription = auth.watchSession().listen((session) => seen.add(session?.userId));
    await expectLater(
      auth.changePassword(currentPassword: _newPassword, newPassword: _newPassword),
      _throwsAuth(AuthFailure.invalidCredentials),
    );
    await auth.changePassword(currentPassword: _password, newPassword: _newPassword);

    final refresh = await other.client.auth.refreshSession().then(
      (_) => 'kept',
      onError: (Object error) => error is AuthException ? '${error.code}' : '${error.runtimeType}',
    );
    expect(refresh, _otherPhoneRefresh);
    // The phone that changed the password keeps its session past a refresh.
    await client.auth.refreshSession();
    await pumpEventQueue();
    await subscription.cancel();
    // No sign-out reached the app: only the session it already had.
    expect(seen, [userId]);

    await auth.signOut();
    await expectLater(
      auth.signIn(email: email, password: _password),
      _throwsAuth(AuthFailure.invalidCredentials),
    );
    await auth.signIn(email: email, password: _newPassword);
    expect((await _signedIn(auth)).userId, userId);
  });
}
