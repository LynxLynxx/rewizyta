import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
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

    for (final (key, host, type) in [
      ('', 'https://reports.invalid', NoopReportingService),
      ('phc_test', '', NoopReportingService),
      ('phc_test', ' ', NoopReportingService),
      ('phc_test', 'https://reports.invalid', PosthogReportingService),
    ]) {
      test('S55: a PostHog key of "$key" and a host of "$host" give $type', () async {
        await Dependencies.instance.init(
          config: AppConfig(
            supabaseUrl: '',
            supabaseKey: '',
            posthogApiKey: key,
            posthogHost: host,
          ),
        );

        // Resolved, never initialised: nothing opens a connection.
        expect(GetIt.instance<ReportingService>().runtimeType, type);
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
      expect(resolved.whereType<RestoreCubit>(), hasLength(1));
      expect(resolved.whereType<SyncService>(), hasLength(1));
      expect(resolved.whereType<DevicesService>(), hasLength(1));
      expect(resolved.whereType<RemindersService>(), hasLength(1));
      expect(resolved.whereType<NoopSyncApi>(), hasLength(1));
      expect(resolved.whereType<NoopAuthApi>(), hasLength(1));
      expect(resolved.whereType<NoopAccountApi>(), hasLength(1));
      expect(resolved.whereType<AccountService>(), hasLength(1));
      // The factories' cubits are the caller's to close; reset closes the singletons.
      for (final cubit in resolved.whereType<BlocBase<Object?>>()) {
        if (cubit is! SessionCubit && cubit is! ConnectionCubit) await cubit.close();
      }
    });
  });
}
