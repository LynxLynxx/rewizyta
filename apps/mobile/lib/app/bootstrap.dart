import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/background_sync.dart';
import 'package:rewizyta/app/integrations/database_reset_notice.dart';
import 'package:rewizyta/app/integrations/open_client_requests.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta/common/share_export.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The one start-up path. Order matters: config, platform SDKs, DI, the
/// session, error handlers, bloc observer, runApp.
Future<void> bootstrap(AppConfig config) async {
  ReportingService? reporting;

  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // An export left by the last run. Not awaited: it never throws, and the
    // start does not wait for it.
    unawaited(clearExports());

    // Before Supabase and the database: a background task must be out of both.
    final startedUp = Completer<void>();
    await takeOverSync(
      ready: startedUp.future,
      sync: () => Dependencies.instance.get<SyncService>().sync(),
    );

    if (config.hasSupabase) {
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseKey,
        authOptions: SecureAuthStorage.authOptions,
      );
    }

    await Dependencies.instance.init(config: config);
    // The session persisted on the phone, read without the network.
    Dependencies.instance.get<AuthService>().init();

    reporting = Dependencies.instance.get<ReportingService>();
    await reporting!.init();
    await Dependencies.instance.get<AnalyticsService>().init();
    Dependencies.instance.get<AnalyticsConsentService>().init();
    final usage = Dependencies.instance.get<UsageService>()..init();
    // The binding keeps the listener for the life of the app.
    AppLifecycleListener(onResume: usage.appOpened);
    // After reporting, because a run starts at once with a session and may
    // report what it skips. Awaited: the restore gate reads what it loads.
    await Dependencies.instance.get<SyncService>().init();
    startedUp.complete();
    scheduleBackgroundSync(
      Dependencies.instance.get<AuthService>().watchSession(),
      config: config,
    );
    Dependencies.instance.get<DevicesService>().init();

    // Set after reporting.init(), so these two replace the SDK's own handlers
    // instead of adding to them: an error is reported once.
    FlutterError.onError = (details) {
      unawaited(
        reporting!.recordError(
          details.exception,
          details.stack ?? StackTrace.current,
          // The library only: the context's text can quote a widget's strings,
          // a client's name among them.
          reason: details.library,
          fatal: true,
        ),
      );
      if (kDebugMode) FlutterError.presentError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(reporting!.recordError(error, stack, fatal: true));
      return true;
    };

    Bloc.observer = AppBlocObserver(reportingService: reporting);

    // No backend, no gate: the app opens on Dziś as before.
    final session = config.hasSupabase ? Dependencies.instance.get<SessionCubit>() : null;
    final router = AppRouterFactory.create(session: session);
    runApp(App(router: router, connection: Dependencies.instance.get<ConnectionCubit>()));
    // After SyncService.init, which has opened the database.
    unawaited(
      DatabaseResetNotice(
        router: router,
        reporting: reporting!,
        hasServer: config.hasSupabase,
      ).start(),
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(
        OpenClientRequests(
          router: router,
          session: session,
          clients: Dependencies.instance.get<ClientsService>(),
        ).start(),
      );
    }
  }, (error, stack) => unawaited(reporting?.recordError(error, stack, fatal: true)));
}
