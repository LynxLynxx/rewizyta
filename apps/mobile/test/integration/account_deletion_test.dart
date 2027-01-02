// Account deletion through the app's real adapters and services against a local
// Supabase, `delete-account` included. Opt-in like sync_round_trip_test.dart:
// `supabase start && supabase db reset`, then `melos run test:integration`.
// Skipped in CI, whose stack runs without edge functions.
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/integrations/supabase_account_api.dart';
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta/app/integrations/supabase_sync_api.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AdminUserAttributes, AuthClientOptions, AuthFlowType, FunctionsClient, SupabaseClient;

// No defaults: the values come from the running stack, never from the repo.
const _url = String.fromEnvironment('SUPABASE_URL');
const _publishable = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _serviceRole = String.fromEnvironment('SUPABASE_SERVICE_ROLE_KEY');
const _password = 'harness-Passw0rd!';

Future<void> _until(bool Function() done, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 15));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException(what);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

SupabaseClient _client(String key) => SupabaseClient(
  _url,
  key,
  authOptions: const AuthClientOptions(
    autoRefreshToken: false,
    authFlowType: AuthFlowType.implicit,
  ),
);

void main() {
  setUpAll(() {
    final missing = {
      'SUPABASE_URL': _url,
      'SUPABASE_PUBLISHABLE_KEY': _publishable,
      'SUPABASE_SERVICE_ROLE_KEY': _serviceRole,
    }.entries.where((define) => define.value.isEmpty).map((define) => define.key);
    if (missing.isNotEmpty) {
      fail(
        'Missing --dart-define ${missing.join(', ')}. Start the local stack '
        '(supabase start && supabase db reset) and run `melos run test:integration`.',
      );
    }
    HttpOverrides.global = null;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test(
    'S322 the account is deleted on the server and the phone is wiped',
    skip: Platform.environment['CI'] == 'true'
        ? 'runs on a developer machine: the CI stack has no edge functions'
        : null,
    () async {
      final admin = _client(_serviceRole);
      addTearDown(admin.dispose);
      final email = 's322-${DateTime.now().microsecondsSinceEpoch}@example.com';
      final userId = (await admin.auth.admin.createUser(
        AdminUserAttributes(
          email: email,
          password: _password,
          emailConfirm: true,
        ),
      )).user!.id;

      // The wiring of dependencies.dart, on an in-memory database.
      final supabase = _client(_publishable);
      final db = AppDatabase(NativeDatabase.memory());
      final session = UserSessionObserverImpl();
      final status = SyncStatusObserverImpl();
      const reporting = NoopReportingService();
      final transaction = TransactionRunnerImpl(db);
      final syncState = SyncStateRepositoryImpl(db);
      final syncRepository = SyncRepositoryImpl(db);
      final serviceTypes = ServiceTypesRepositoryImpl(db);
      final equipment = EquipmentRepositoryImpl(db);
      final visits = VisitsRepositoryImpl(db);
      final auth = AuthServiceImpl(
        SupabaseAuthApi(supabase.auth),
        session,
        const NoopReportingService(),
        clearExports: () async {},
      );
      final devices = DevicesServiceImpl(
        const NoopPushNotificationsService(),
        DevicesRepositoryImpl(db),
        syncState,
        transaction,
        session,
        status,
        reporting,
        platform: DevicePlatform.android,
      );
      final sync = SyncServiceImpl(
        SupabaseSyncApi(supabase.rest),
        syncRepository,
        syncState,
        transaction,
        visits,
        equipment,
        serviceTypes,
        CatalogServiceImpl(
          TradesRepositoryImpl(db),
          serviceTypes,
          equipment,
          visits,
          transaction,
          session,
          syncState,
          status,
          serviceTypeName: (template) => template.localizedName(
            lookupAppLocalizations(const Locale('pl')),
          ),
        ),
        devices,
        session,
        status,
        reporting,
        online: const Stream.empty(),
      );
      final consent = AnalyticsConsentServiceImpl(
        const NoopAnalyticsService(),
        AppSettingsRepositoryImpl(db),
        transaction,
        session,
        available: true,
      );
      var exportsCleared = false;
      final api = SupabaseAccountApi(supabase.functions);
      final account = AccountServiceImpl(
        api,
        sync,
        syncRepository,
        auth,
        consent,
        // Not the app's: that one deletes folders of this machine's temp directory.
        clearExports: () async => exportsCleared = true,
      );
      addTearDown(() async {
        await consent.dispose();
        await sync.dispose();
        await devices.dispose();
        await auth.dispose();
        await db.close();
        await supabase.dispose();
      });

      Future<int> count(String table) async =>
          (await db.customSelect('SELECT * FROM $table').get()).length;

      auth.init();
      await sync.init();
      devices.init();
      consent.init();
      await auth.signIn(email: email, password: _password);
      await _until(() => session.session?.userId == userId, 'session');
      await sync.sync();
      expect(sync.status.lastError, isNull);
      expect(await count('profiles'), 1);
      final firstToken = supabase.auth.currentSession!.accessToken;
      var token = firstToken;
      final tokens = supabase.auth.onAuthStateChange.listen(
        (state) => token = state.session?.accessToken ?? token,
      );
      addTearDown(tokens.cancel);

      // 1. A wrong password leaves the session and the account.
      await expectLater(
        account.deleteAccount(password: 'not-$_password'),
        throwsA(
          isA<AuthFailedException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.invalidCredentials,
          ),
        ),
      );
      expect(session.session?.userId, userId);
      expect((await admin.auth.admin.getUserById(userId)).user?.id, userId);
      expect(await count('profiles'), 1);

      // 2. The right one deletes it and empties the phone.
      await account.deleteAccount(password: _password);

      expect(session.session, isNull);
      expect(exportsCleared, isTrue);
      for (final table in [...SyncRepository.tables, 'outbox']) {
        expect(await count(table), 0, reason: table);
      }
      expect(await syncState.read(SyncStateKey.userId), isNull);
      expect(await syncState.read(SyncStateKey.deletionSentFor), isNull);

      // The deletion went out on a new sign-in.
      expect(token, isNot(firstToken));

      // 3. The password is refused, and a repeat with the old token succeeds.
      await expectLater(
        auth.signIn(email: email, password: _password),
        throwsA(
          isA<AuthFailedException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.invalidCredentials,
          ),
        ),
      );
      final stale = FunctionsClient('$_url/functions/v1', {
        'apikey': _publishable,
        'Authorization': 'Bearer $token',
      });
      addTearDown(stale.dispose);
      await expectLater(SupabaseAccountApi(stale).delete(), completes);
    },
  );
}
