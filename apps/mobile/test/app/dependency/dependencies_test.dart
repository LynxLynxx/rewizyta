import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/posthog_analytics_service.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group(Dependencies, () {
    const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('rewizyta_dependencies');
      // The database reads its key from the keystore.
      FlutterSecureStorage.setMockInitialValues({});
      // drift_flutter asks where the database file and sqlite's temp files go.
      messenger.setMockMethodCallHandler(pathProvider, (_) async => temp.path);
    });

    tearDown(() async {
      await Dependencies.instance.reset;
      messenger.setMockMethodCallHandler(pathProvider, null);
      temp.deleteSync(recursive: true);
    });

    test('without a backend, a phone with no network still counts as online', () async {
      // As the plugin does, the current state arrives on listen.
      const connectivity = EventChannel('dev.fluttercommunity.plus/connectivity_status');
      messenger.setMockStreamHandler(
        connectivity,
        MockStreamHandler.inline(onListen: (_, events) => events.success(['none'])),
      );
      addTearDown(() => messenger.setMockStreamHandler(connectivity, null));
      await Dependencies.instance.init(
        config: const AppConfig(
          supabaseUrl: '',
          supabaseKey: '',
          posthogApiKey: '',
          posthogHost: '',
        ),
      );
      final sync = GetIt.instance<SyncService>();

      await sync.init();
      await pumpEventQueue();

      expect(sync.status.isOnline, isTrue);
    });

    const off = AnalyticsConsent.unavailable;
    for (final (key, host, type, analytics, consent) in [
      ('', 'https://reports.invalid', NoopReportingService, NoopAnalyticsService, off),
      ('phc_test', '', NoopReportingService, NoopAnalyticsService, off),
      ('phc_test', ' ', NoopReportingService, NoopAnalyticsService, off),
      (
        'phc_test',
        'https://reports.invalid',
        PosthogReportingService,
        PosthogAnalyticsService,
        AnalyticsConsent.undecided,
      ),
    ]) {
      test('S55, S192: a PostHog key of "$key" and a host of "$host" give $type', () async {
        await Dependencies.instance.init(
          config: AppConfig(
            supabaseUrl: '',
            supabaseKey: '',
            posthogApiKey: key,
            posthogHost: host,
          ),
        );

        // Resolved, never initialised: nothing opens a connection.
        final reporting = GetIt.instance<ReportingService>();
        expect(reporting.runtimeType, type);
        expect(GetIt.instance<AnalyticsService>().runtimeType, analytics);
        // Reporting sets the SDK up, so it must hold the analytics filter.
        if (reporting is PosthogReportingService) {
          final posthog = GetIt.instance<AnalyticsService>() as PosthogAnalyticsService;
          expect(reporting.filter, posthog.filter);
        }

        final service = GetIt.instance<AnalyticsConsentService>()..init();
        GetIt.instance<UserSessionObserver>().session = const UserSession(userId: 'u1');
        // The stored answer is read from the database, on real I/O.
        if (consent != off) await service.watch().firstWhere((value) => value != off);
        await pumpEventQueue();
        expect(service.consent, consent);
      });
    }

    test('without a backend, every registration resolves', () async {
      await Dependencies.instance.init(
        config: const AppConfig(
          supabaseUrl: '',
          supabaseKey: '',
          posthogApiKey: '',
          posthogHost: '',
        ),
      );

      // Every lazy singleton built and every factory called once.
      final resolved = GetIt.instance.findAll<Object>(
        instantiateLazySingletons: true,
        callFactories: true,
      );

      // The database opens only on a query, and SyncService.init would swallow a failure.
      final rows = await GetIt.instance<AppDatabase>().customSelect('SELECT 1').get();
      expect(rows, hasLength(1));
      expect(resolved.whereType<SessionCubit>(), hasLength(1));
      expect(resolved.whereType<ConnectionCubit>(), hasLength(1));
      expect(resolved.whereType<SignInCubit>(), hasLength(1));
      expect(resolved.whereType<DeleteAccountCubit>(), hasLength(1));
      expect(resolved.whereType<ChangePasswordCubit>(), hasLength(1));
      expect(resolved.whereType<RestoreCubit>(), hasLength(1));
      expect(resolved.whereType<SyncService>(), hasLength(1));
      expect(resolved.whereType<DevicesService>(), hasLength(1));
      expect(resolved.whereType<RemindersService>(), hasLength(1));
      expect(resolved.whereType<UsageService>(), hasLength(1));
      expect(resolved.whereType<NoopSyncApi>(), hasLength(1));
      expect(resolved.whereType<NoopAuthApi>(), hasLength(1));
      expect(resolved.whereType<NoopAccountApi>(), hasLength(1));
      expect(resolved.whereType<AccountService>(), hasLength(1));
      expect(resolved.whereType<RemindersCubit>(), hasLength(1));
      // The factories' cubits are the caller's to close; reset closes the singletons.
      for (final cubit in resolved.whereType<BlocBase<Object?>>()) {
        if (cubit is! SessionCubit && cubit is! ConnectionCubit) await cubit.close();
      }
    });
  });
}
