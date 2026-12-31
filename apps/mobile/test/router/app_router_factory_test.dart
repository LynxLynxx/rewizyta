import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/onboarding/onboarding_page.dart';
import 'package:rewizyta/pages/restore/restore_page.dart';
import 'package:rewizyta/pages/sign_in/sign_in_page.dart';
import 'package:rewizyta/pages/today/today_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/restore_route.dart';
import 'package:rewizyta/router/routes/routing/sign_in_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

import '../helpers/pump_app.dart';

class MockAuthService() extends Mock implements AuthService;

class MockSyncService() extends Mock implements SyncService;

class MockRestoreCubit() extends MockCubit<RestoreState> implements RestoreCubit;

class MockTodayCubit() extends MockCubit<TodayState> implements TodayCubit;

class MockSignInCubit() extends MockCubit<SignInState> implements SignInCubit;

class MockAccountService() extends Mock implements AccountService;

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockCatalogService() extends Mock implements CatalogService;

class MockProfileService() extends Mock implements ProfileService;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const user = UserSession(userId: 'user-1');
  late MockAuthService authService;
  late MockSyncService syncService;
  late StreamController<UserSession?> sessions;
  late StreamController<SyncStatus> statuses;
  UserSession? session;
  var isRestored = true;

  setUp(() {
    authService = MockAuthService();
    syncService = MockSyncService();
    sessions = StreamController<UserSession?>.broadcast();
    statuses = StreamController<SyncStatus>.broadcast();
    session = null;
    isRestored = true;
    when(authService.watchSession).thenAnswer((_) => sessions.stream);
    when(() => authService.session).thenAnswer((_) => session);
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
    when(() => syncService.isRestored).thenAnswer((_) => isRestored);
    when(() => syncService.status).thenReturn(const SyncStatus());

    final today = MockTodayCubit();
    when(() => today.state).thenReturn(const TodayState());
    when(() => today.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => today.signalStream).thenAnswer((_) => const Stream.empty());
    final signIn = MockSignInCubit();
    when(() => signIn.state).thenReturn(const SignInState());
    when(() => signIn.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => signIn.signalStream).thenAnswer((_) => const Stream.empty());
    final restore = MockRestoreCubit();
    when(() => restore.state).thenReturn(const RestoreRunning());
    _TestDependencies()
      ..factory<TodayCubit>(() => today)
      ..factory<SignInCubit>(() => signIn)
      ..factory<RestoreCubit>(() => restore);
  });

  tearDown(() async {
    await sessions.close();
    await statuses.close();
    await Dependencies.instance.reset;
  });

  Future<GoRouter> pumpRouter(WidgetTester tester, {SessionCubit? session}) async {
    final router = AppRouterFactory.create(session: session);
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pump();
    return router;
  }

  /// Without [restored], the phone holds the account's data.
  SessionCubit sessionCubit({UserSession? persisted, bool restored = true}) {
    session = persisted;
    isRestored = restored;
    final cubit = SessionCubit(authService, syncService)..init();
    addTearDown(cubit.close);
    return cubit;
  }

  /// A session change as AuthService reports it.
  void signIn(UserSession? user) {
    session = user;
    sessions.add(user);
  }

  group('without a backend', () {
    testWidgets('there is no gate: the app opens on Dziś', (tester) async {
      final router = await pumpRouter(tester);

      expect(router.state.uri.path, '/today');
      expect(find.byType(TodayView), findsOneWidget);
    });

    test('the auth API is the no-op one and nobody is signed in', () async {
      // The real container, not the page cubits above.
      await Dependencies.instance.reset;
      await Dependencies.instance.init(
        config: const AppConfig(
          supabaseUrl: '',
          supabaseKey: '',
          posthogApiKey: '',
          posthogHost: '',
        ),
      );

      expect(Dependencies.instance.get<AuthApi>(), isA<NoopAuthApi>());
      Dependencies.instance.get<AuthService>().init();
      expect(Dependencies.instance.get<AuthService>().session, isNull);
    });
  });

  group('with a backend', () {
    testWidgets('no session opens Logowanie, without the tab bar', (tester) async {
      final router = await pumpRouter(tester, session: sessionCubit());

      expect(router.state.uri.path, const SignInRoute().location);
      expect(find.byType(SignInView), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('a persisted session opens Dziś and keeps Logowanie away', (tester) async {
      final router = await pumpRouter(tester, session: sessionCubit(persisted: user));

      expect(router.state.uri.path, '/today');

      router.go(const SignInRoute().location);
      await tester.pump();

      expect(router.state.uri.path, '/today');
    });

    testWidgets('signing in leaves for Dziś; a sign-out from the server comes back', (
      tester,
    ) async {
      final router = await pumpRouter(tester, session: sessionCubit());

      signIn(user);
      await tester.pump();
      await tester.pump();
      // Past the page transition; Dziś's spinner never settles.
      await tester.pump(const Duration(seconds: 1));
      expect(router.state.uri.path, '/today');
      expect(find.byType(TodayView), findsOneWidget);

      signIn(null);
      await tester.pump();
      await tester.pump();
      expect(router.state.uri.path, const SignInRoute().location);
    });

    testWidgets('a session whose data the phone lacks opens the restore screen', (tester) async {
      final router = await pumpRouter(
        tester,
        session: sessionCubit(persisted: user, restored: false),
      );

      expect(router.state.uri.path, const RestoreRoute().location);
      expect(find.byType(RestoreView), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      router.go('/clients');
      await tester.pump();
      expect(router.state.uri.path, const RestoreRoute().location);
    });

    testWidgets('another account signing in restores, then the app opens when the pull lands', (
      tester,
    ) async {
      final router = await pumpRouter(tester, session: sessionCubit());

      // The phone holds another account's data: not restored for this one.
      isRestored = false;
      signIn(const UserSession(userId: 'user-2'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(router.state.uri.path, const RestoreRoute().location);

      isRestored = true;
      statuses.add(const SyncStatus(restoredUserId: 'user-2'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(router.state.uri.path, '/today');
      expect(find.byType(TodayView), findsOneWidget);
    });

    testWidgets('signing out on the restore screen opens Logowanie', (tester) async {
      final router = await pumpRouter(
        tester,
        session: sessionCubit(persisted: user, restored: false),
      );

      signIn(null);
      await tester.pump();
      await tester.pump();

      expect(router.state.uri.path, const SignInRoute().location);
    });
  });

  group('first run', () {
    const onboarding = '/onboarding';

    /// The account on this phone, with or without a catalogue.
    SyncStatus restoredStatus({required bool needsOnboarding}) =>
        SyncStatus(restoredUserId: 'user-1', needsOnboarding: needsOnboarding);

    testWidgets('S23: the screen stays when the gate turns ready, then the Today tab opens', (
      tester,
    ) async {
      var status = restoredStatus(needsOnboarding: true);
      when(() => syncService.status).thenAnswer((_) => status);
      var created = 0;
      final cubit = MockOnboardingCubit();
      when(() => cubit.state).thenReturn(const OnboardingState());
      when(cubit.init).thenAnswer((_) async {});
      when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
      when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
      _TestDependencies().factory<OnboardingCubit>(() {
        created++;
        return cubit;
      });
      final session = sessionCubit(persisted: user);
      final router = await pumpRouter(tester, session: session);

      expect(router.state.uri.path, onboarding);
      expect(find.byType(NavigationBar), findsNothing);

      status = restoredStatus(needsOnboarding: false);
      statuses.add(status);
      await tester.pump();
      await tester.pump();

      expect(session.state.gate, SessionGate.ready);
      expect(router.state.uri.path, onboarding);
      expect(find.byType(OnboardingView), findsOneWidget);
      expect(created, 1);

      router.go('/today');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(router.state.uri.path, '/today');
    });

    // The status and both cubit streams are asynchronous: the gate must be
    // ready before the screen navigates, or the redirect sends it back.
    testWidgets('skipping the first-run screen opens the Today tab', (tester) async {
      final observer = SyncStatusObserverImpl()..status = restoredStatus(needsOnboarding: true);
      addTearDown(observer.dispose);
      when(() => syncService.status).thenAnswer((_) => observer.status);
      when(syncService.watchStatus).thenAnswer((_) => observer.watchStatus());
      final catalog = MockCatalogService();
      when(catalog.watchTrades).thenAnswer((_) => Stream.value(const []));
      // As the real one: the flag is cleared last, just before it returns.
      when(catalog.ensureDefaults).thenAnswer((_) async {
        observer.status = observer.status.copyWith(needsOnboarding: false);
      });
      final profiles = MockProfileService();
      when(profiles.watch).thenAnswer((_) => Stream.value(null));
      final consent = MockAnalyticsConsentService();
      when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
      _TestDependencies().factory<OnboardingCubit>(
        () => OnboardingCubit(
          catalog,
          profiles,
          MockAccountService(),
          const NoopCallerCardRoleService(),
          const NoopContactsService(),
          consent,
        ),
      );
      final router = await pumpRouter(tester, session: sessionCubit(persisted: user));
      await tester.pump();

      final context = tester.element(find.byType(OnboardingView));
      await tester.tap(find.text(AppLocalizations.of(context).onboardingSkip));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(router.state.uri.path, '/today');
    });
  });

  test('sessionRedirect', () {
    String? at(SessionGate gate, String location) =>
        sessionRedirect(gate: gate, location: location);

    expect(at(SessionGate.signedOut, '/clients/1'), '/sign-in');
    expect(at(SessionGate.signedOut, '/restore'), '/sign-in');
    expect(at(SessionGate.signedOut, '/sign-in'), isNull);
    expect(at(SessionGate.restoring, '/today'), '/restore');
    expect(at(SessionGate.restoring, '/sign-in'), '/restore');
    expect(at(SessionGate.restoring, '/restore'), isNull);
    expect(at(SessionGate.ready, '/sign-in'), '/today');
    expect(at(SessionGate.ready, '/restore'), '/today');
    expect(at(SessionGate.ready, '/clients/1'), isNull);
    expect(at(SessionGate.ready, '/onboarding'), isNull);
    for (final location in ['/today', '/clients/1', '/restore', '/sign-in']) {
      expect(at(SessionGate.onboarding, location), '/onboarding');
    }
    expect(at(SessionGate.onboarding, '/onboarding'), isNull);
    expect(at(SessionGate.signedOut, '/onboarding'), '/sign-in');
    expect(at(SessionGate.restoring, '/onboarding'), '/restore');
  });
}
