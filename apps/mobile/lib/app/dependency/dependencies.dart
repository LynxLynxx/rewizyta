import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/integrations/android_caller_card_role_service.dart';
import 'package:rewizyta/app/integrations/connectivity_online.dart';
import 'package:rewizyta/app/integrations/deferred_analytics_service.dart';
import 'package:rewizyta/app/integrations/encrypted_database.dart';
import 'package:rewizyta/app/integrations/flutter_contacts_service.dart';
import 'package:rewizyta/app/integrations/platform_geocoding_service.dart';
import 'package:rewizyta/app/integrations/posthog_analytics_service.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';
import 'package:rewizyta/app/integrations/supabase_account_api.dart';
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta/app/integrations/supabase_sync_api.dart';
import 'package:rewizyta/common/share_export.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The single DI container. Manual registration, strictly bottom-up: a tier
/// may only resolve types registered in an earlier tier. Reading [init] top to
/// bottom is the architecture diagram.
///
/// Register against the interface (`registerLazySingleton<ClientsRepository>`)
/// so tests can substitute fakes; add `dispose:` to anything that owns a
/// stream, a database handle or is a cubit.
final class Dependencies._() extends DependencyProvider {
  static final Dependencies instance = Dependencies._();

  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  @override
  Future<void> get reset => super.reset.whenComplete(() => _isInitialized = false);

  /// With [readOnly] the database is opened for reading only; everything else is
  /// the same, and lazy.
  Future<void> init({required AppConfig config, bool readOnly = false}) async {
    // Async so that registerSingletonAsync + allReady() can slot in later.
    await Future<void>.value();
    DependencyProvider.instance = this;

    // Tier 0 - config. The only eager registration.
    registerSingleton<AppConfig>(config);

    _registerDatabases(readOnly: readOnly);
    _registerObservers();
    _registerNetwork();
    _registerRepositories();
    _registerSyncManagers();
    _registerReporting();
    _registerServices();
    _registerBlocs();

    _isInitialized = true;
  }

  /// Tier 1 - the local database, the deepest resource.
  void _registerDatabases({required bool readOnly}) {
    registerLazySingleton<AppDatabase>(
      () => AppDatabase(readOnly ? openEncryptedDatabaseForReading() : openEncryptedDatabase()),
      // Closing a database that failed to open rethrows why, which would stop
      // the reset halfway; there is nothing to close then.
      dispose: (db) => db.close().onError<DatabaseEncryptionException>((_, _) {}),
    );
  }

  /// Tier 2 - broadcast holders of shared domain state (session, sync status).
  /// Services write to them, cubits read through services.
  void _registerObservers() {
    registerLazySingleton<UserSessionObserver>(
      UserSessionObserverImpl.new,
      dispose: (observer) => observer.dispose(),
    );
    registerLazySingleton<SyncStatusObserver>(
      SyncStatusObserverImpl.new,
      dispose: (observer) => observer.dispose(),
    );
  }

  /// Tier 3 - the Supabase client: auth, the sync RPCs and the account
  /// functions. The only mock seam: everything above stays identical in a
  /// mocked build.
  void _registerNetwork() {
    // Lazy: nothing touches Supabase.instance in a build without a backend.
    registerLazySingleton<AuthApi>(
      () => get<AppConfig>().hasSupabase
          ? SupabaseAuthApi(Supabase.instance.client.auth)
          : const NoopAuthApi(),
    );
    registerLazySingleton<SyncApi>(
      () => get<AppConfig>().hasSupabase
          ? SupabaseSyncApi(Supabase.instance.client.rest)
          : const NoopSyncApi(),
    );
    registerLazySingleton<AccountApi>(
      () => get<AppConfig>().hasSupabase
          ? SupabaseAccountApi(Supabase.instance.client.functions)
          : const NoopAccountApi(),
    );
  }

  /// Tier 4 - repositories over the database. No caching, no orchestration.
  void _registerRepositories() {
    registerLazySingleton<AppSettingsRepository>(
      () => AppSettingsRepositoryImpl(get<AppDatabase>()),
    );
    registerLazySingleton<TransactionRunner>(() => TransactionRunnerImpl(get<AppDatabase>()));
    registerLazySingleton<AppointmentsRepository>(
      () => AppointmentsRepositoryImpl(get<AppDatabase>()),
    );
    registerLazySingleton<ClientsRepository>(() => ClientsRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<DevicesRepository>(() => DevicesRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<TradesRepository>(() => TradesRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<ServiceTypesRepository>(
      () => ServiceTypesRepositoryImpl(get<AppDatabase>()),
    );
    registerLazySingleton<EquipmentRepository>(() => EquipmentRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<VisitsRepository>(() => VisitsRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<VisitItemsRepository>(() => VisitItemsRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<SyncRepository>(() => SyncRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<SyncStateRepository>(() => SyncStateRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<ProfilesRepository>(() => ProfilesRepositoryImpl(get<AppDatabase>()));
    registerLazySingleton<RemindersRepository>(() => RemindersRepositoryImpl(get<AppDatabase>()));
  }

  /// Tier 5 - sync managers. Empty: SyncService (tier 7) pushes and pulls
  /// itself, and it reports skipped rows through ReportingService (tier 6).
  void _registerSyncManagers() {}

  /// Tier 6 - analytics, crash reporting, push, contacts, geocoding, the
  /// call-screening role. Vendor
  /// adapters are chosen here and nowhere else; an empty key in AppConfig
  /// means the no-op. Contacts and the platform geocoder need no key, so their
  /// plugins are always on.
  void _registerReporting() {
    registerLazySingleton<ReportingService>(() {
      final config = get<AppConfig>();
      return config.hasPosthog
          ? PosthogReportingService(
              apiKey: config.posthogApiKey,
              host: config.posthogHost,
              // The SDK is set up once, with both filters.
              filter: switch (get<AnalyticsService>()) {
                final PosthogAnalyticsService analytics => analytics.filter,
                _ => null,
              },
            )
          : const NoopReportingService();
    });
    registerLazySingleton<AnalyticsService>(
      () => get<AppConfig>().hasPosthog ? PosthogAnalyticsService() : const NoopAnalyticsService(),
    );
    registerLazySingleton<PushNotificationsService>(NoopPushNotificationsService.new);
    registerLazySingleton<ContactsService>(FlutterContactsService.new);
    registerLazySingleton<GeocodingService>(PlatformGeocodingService.new);
    registerLazySingleton<CallerCardRoleService>(
      () => defaultTargetPlatform == TargetPlatform.android
          ? const AndroidCallerCardRoleService()
          : const NoopCallerCardRoleService(),
    );
  }

  /// Tier 7 - domain services, the only tier cubits may inject.
  void _registerServices() {
    registerLazySingleton<AnalyticsConsentService>(
      () => AnalyticsConsentServiceImpl(
        get<AnalyticsService>(),
        get<AppSettingsRepository>(),
        get<TransactionRunner>(),
        get<UserSessionObserver>(),
        available: get<AppConfig>().hasPosthog,
      ),
      dispose: (service) => service.dispose(),
    );
    registerLazySingleton<AuthService>(
      () => AuthServiceImpl(
        get<AuthApi>(),
        get<UserSessionObserver>(),
        get<ReportingService>(),
        clearExports: () => clearExports(rethrowFailure: true),
      ),
      dispose: (service) => service.dispose(),
    );
    registerLazySingleton<DevicesService>(
      () => DevicesServiceImpl(
        get<PushNotificationsService>(),
        get<DevicesRepository>(),
        get<SyncStateRepository>(),
        get<TransactionRunner>(),
        get<UserSessionObserver>(),
        get<SyncStatusObserver>(),
        get<ReportingService>(),
        platform: defaultTargetPlatform == TargetPlatform.iOS
            ? DevicePlatform.ios
            : DevicePlatform.android,
      ),
      dispose: (service) => service.dispose(),
    );
    registerLazySingleton<SyncService>(
      () => SyncServiceImpl(
        get<SyncApi>(),
        get<SyncRepository>(),
        get<SyncStateRepository>(),
        get<TransactionRunner>(),
        get<VisitsRepository>(),
        get<EquipmentRepository>(),
        get<ServiceTypesRepository>(),
        get<CatalogService>(),
        get<DevicesService>(),
        get<UserSessionObserver>(),
        get<SyncStatusObserver>(),
        get<ReportingService>(),
        // Without a backend nothing listens, so the offline banner never shows.
        online: get<AppConfig>().hasSupabase ? isOnline(Connectivity()) : const Stream.empty(),
      ),
      dispose: (service) => service.dispose(),
    );
    registerLazySingleton<SyncOwnerService>(
      () => SyncOwnerServiceImpl(get<SyncStateRepository>()),
    );
    registerLazySingleton<AccountService>(
      () => AccountServiceImpl(
        get<AccountApi>(),
        get<SyncService>(),
        get<SyncRepository>(),
        get<AuthService>(),
        get<AnalyticsConsentService>(),
        clearExports: clearExports,
      ),
    );
    registerLazySingleton<RemindersService>(
      () => RemindersServiceImpl(get<RemindersRepository>(), get<TransactionRunner>()),
    );
    registerLazySingleton<ClientsService>(
      () => ClientsServiceImpl(
        get<ClientsRepository>(),
        get<EquipmentService>(),
        get<VisitsService>(),
        get<TransactionRunner>(),
        get<GeocodingService>(),
        get<RemindersService>(),
        DeferredAnalyticsService(get<AnalyticsService>),
      ),
    );
    registerLazySingleton<CatalogService>(
      () => CatalogServiceImpl(
        get<TradesRepository>(),
        get<ServiceTypesRepository>(),
        get<EquipmentRepository>(),
        get<VisitsRepository>(),
        get<TransactionRunner>(),
        get<UserSessionObserver>(),
        get<SyncStateRepository>(),
        get<SyncStatusObserver>(),
        // A recreated service type takes the catalogue's name in the product
        // language, the one rows are written in.
        serviceTypeName: (template) =>
            template.localizedName(lookupAppLocalizations(const Locale('pl'))),
      ),
    );
    registerLazySingleton<EquipmentService>(
      () => EquipmentServiceImpl(
        get<EquipmentRepository>(),
        get<ServiceTypesRepository>(),
        get<VisitsRepository>(),
        get<TransactionRunner>(),
      ),
    );
    registerLazySingleton<AppointmentsService>(
      () => AppointmentsServiceImpl(
        get<AppointmentsRepository>(),
        get<ProfilesRepository>(),
        get<TransactionRunner>(),
      ),
    );
    registerLazySingleton<DayPlanService>(
      () => DayPlanServiceImpl(
        get<AppointmentsRepository>(),
        get<ProfilesRepository>(),
        get<TransactionRunner>(),
      ),
    );
    registerLazySingleton<ProfileService>(
      () => ProfileServiceImpl(get<ProfilesRepository>(), get<GeocodingService>()),
    );
    registerLazySingleton<VisitsService>(
      () => VisitsServiceImpl(
        get<VisitsRepository>(),
        get<VisitItemsRepository>(),
        get<EquipmentRepository>(),
        get<ServiceTypesRepository>(),
        get<AppointmentsRepository>(),
        get<TransactionRunner>(),
        DeferredAnalyticsService(get<AnalyticsService>),
      ),
    );
    registerLazySingleton<UsageService>(
      () => UsageServiceImpl(
        get<AnalyticsService>(),
        get<AnalyticsConsentService>(),
        get<RemindersService>(),
        get<SyncOwnerService>(),
        get<UserSessionObserver>(),
      ),
      dispose: (service) => service.dispose(),
    );
  }

  /// Tier 8 - cubits. Per-page cubits are factories (the page's BlocProvider
  /// closes them); app-wide ones are lazy singletons with a dispose hook.
  void _registerBlocs() {
    registerLazySingleton<SessionCubit>(
      () => SessionCubit(get<AuthService>(), get<SyncService>())..init(),
      dispose: (cubit) => cubit.close(),
    );
    registerLazySingleton<ConnectionCubit>(
      () => ConnectionCubit(get<SyncService>())..init(),
      dispose: (cubit) => cubit.close(),
    );
    registerFactory<SignInCubit>(() => SignInCubit(get<AuthService>()));
    registerFactory<RestoreCubit>(() => RestoreCubit(get<SyncService>(), get<AuthService>()));
    registerFactory<OnboardingCubit>(
      () => OnboardingCubit(
        get<CatalogService>(),
        get<ProfileService>(),
        get<AccountService>(),
        get<CallerCardRoleService>(),
        get<ContactsService>(),
        get<AnalyticsConsentService>(),
      ),
    );
    registerFactory<CatalogCubit>(() => CatalogCubit(get<CatalogService>()));
    registerFactory<ServiceTypeFormCubit>(() => ServiceTypeFormCubit(get<CatalogService>()));
    registerFactory<ClientsCubit>(
      () => ClientsCubit(get<ClientsService>(), get<EquipmentService>()),
    );
    registerFactory<ClientDetailCubit>(
      () => ClientDetailCubit(
        get<ClientsService>(),
        get<EquipmentService>(),
        get<CatalogService>(),
        get<VisitsService>(),
        get<AppointmentsService>(),
        get<ProfileService>(),
        get<RemindersService>(),
      ),
    );
    registerFactory<BookingCubit>(
      () => BookingCubit(get<AppointmentsService>(), get<DayPlanService>(), get<ClientsService>()),
    );
    registerFactory<ClientFormCubit>(
      () => ClientFormCubit(
        get<ClientsService>(),
        get<EquipmentService>(),
        get<CatalogService>(),
        get<ContactsService>(),
      ),
    );
    registerFactory<ContactsImportCubit>(
      () => ContactsImportCubit(get<ContactsService>(), get<ClientsService>()),
    );
    registerFactory<VisitFormCubit>(
      () => VisitFormCubit(get<EquipmentService>(), get<CatalogService>(), get<VisitsService>()),
    );
    registerFactory<DueCubit>(
      () => DueCubit(
        get<ClientsService>(),
        get<EquipmentService>(),
        get<CatalogService>(),
        get<AppointmentsService>(),
        get<RemindersService>(),
        get<ProfileService>(),
      ),
    );
    registerFactory<RemindersCubit>(
      () => RemindersCubit(
        get<ClientsService>(),
        get<EquipmentService>(),
        get<AppointmentsService>(),
        get<RemindersService>(),
        get<ProfileService>(),
      ),
    );
    registerFactory<SettingsCubit>(() => SettingsCubit(get<ProfileService>()));
    registerFactory<AccountCubit>(
      () => AccountCubit(
        get<AuthService>(),
        get<SyncService>(),
        get<AnalyticsConsentService>(),
        get<AccountService>(),
      ),
    );
    registerFactory<DeleteAccountCubit>(() => DeleteAccountCubit(get<AccountService>()));
    registerFactory<ChangePasswordCubit>(() => ChangePasswordCubit(get<AccountService>()));
    registerFactory<MonthSummaryCubit>(
      () => MonthSummaryCubit(
        get<VisitsService>(),
        get<EquipmentService>(),
        get<CatalogService>(),
      ),
    );
    registerFactory<TodayCubit>(
      () => TodayCubit(
        get<DayPlanService>(),
        get<ClientsService>(),
        get<EquipmentService>(),
        get<CatalogService>(),
        get<AppointmentsService>(),
      ),
    );
  }
}
