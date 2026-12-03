import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/pages/sign_in/sign_in_page.dart';
import 'package:rewizyta/pages/today/today_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/sign_in_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

class MockAuthService() extends Mock implements AuthService;

class MockTodayCubit() extends MockCubit<TodayState> implements TodayCubit;

class MockSignInCubit() extends MockCubit<SignInState> implements SignInCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const user = UserSession(userId: 'user-1');
  late MockAuthService authService;
  late StreamController<UserSession?> sessions;

  setUp(() {
    authService = MockAuthService();
    sessions = StreamController<UserSession?>.broadcast();
    when(authService.watchSession).thenAnswer((_) => sessions.stream);

    final today = MockTodayCubit();
    when(() => today.state).thenReturn(const TodayState());
    when(() => today.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => today.signalStream).thenAnswer((_) => const Stream.empty());
    final signIn = MockSignInCubit();
    when(() => signIn.state).thenReturn(const SignInState());
    when(() => signIn.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => signIn.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies()
      ..factory<TodayCubit>(() => today)
      ..factory<SignInCubit>(() => signIn);
  });

  tearDown(() async {
    await sessions.close();
    await Dependencies.instance.reset;
  });

  Future<GoRouter> pumpRouter(WidgetTester tester, {SessionCubit? session}) async {
    final router = AppRouterFactory.create(session: session);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pump();
    return router;
  }

  SessionCubit sessionCubit({UserSession? persisted}) {
    when(() => authService.session).thenReturn(persisted);
    final cubit = SessionCubit(authService)..init();
    addTearDown(cubit.close);
    return cubit;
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
          sentryDsn: '',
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

      sessions.add(user);
      await tester.pump();
      await tester.pump();
      // Past the page transition; Dziś's spinner never settles.
      await tester.pump(const Duration(seconds: 1));
      expect(router.state.uri.path, '/today');
      expect(find.byType(TodayView), findsOneWidget);

      sessions.add(null);
      await tester.pump();
      await tester.pump();
      expect(router.state.uri.path, const SignInRoute().location);
    });
  });

  test('sessionRedirect', () {
    expect(sessionRedirect(isSignedIn: false, location: '/clients/1'), '/sign-in');
    expect(sessionRedirect(isSignedIn: false, location: '/sign-in'), isNull);
    expect(sessionRedirect(isSignedIn: true, location: '/sign-in'), '/today');
    expect(sessionRedirect(isSignedIn: true, location: '/clients/1'), isNull);
  });
}
