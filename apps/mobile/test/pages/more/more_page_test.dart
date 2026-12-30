import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/catalog/catalog_page.dart';
import 'package:rewizyta/pages/month/month_page.dart';
import 'package:rewizyta/pages/onboarding/onboarding_page.dart';
import 'package:rewizyta/pages/settings/settings_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/more_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

import '../../helpers/pump_app.dart';

class MockCatalogCubit() extends MockCubit<CatalogState> implements CatalogCubit;

class MockSettingsCubit() extends MockCubit<SettingsState> implements SettingsCubit;

class MockMonthSummaryCubit() extends MockCubit<MonthSummaryState> implements MonthSummaryCubit;

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  tearDown(() => Dependencies.instance.reset);

  // The app's own router, so the tab, its branch and the nested route are
  // what the user gets.
  testWidgets('Usługi i cykle opens the editor inside the Więcej tab', (tester) async {
    final catalog = MockCatalogCubit();
    when(() => catalog.state).thenReturn(const CatalogState(status: ListStatus.ready));
    when(() => catalog.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => catalog.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<CatalogCubit>(() => catalog);
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();

    // The app bar title and the tab.
    expect(find.text('Więcej'), findsNWidgets(2));
    await tester.tap(find.text('Usługi i cykle'));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogView), findsOneWidget);
    expect(router.state.uri.path, '/more/services');
    verify(catalog.init).called(1);
    // Under the tab bar, not over it.
    expect(find.text('Więcej'), findsOneWidget);
  });

  testWidgets('Podsumowanie miesiąca opens the summary inside the Więcej tab', (tester) async {
    final month = MockMonthSummaryCubit();
    when(() => month.state).thenReturn(const MonthSummaryState());
    when(() => month.errorStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<MonthSummaryCubit>(() => month);
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Podsumowanie miesiąca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MonthView), findsOneWidget);
    expect(router.state.uri.path, '/more/summary');
    verify(month.init).called(1);
  });

  testWidgets('Ustawienia opens the settings inside the Więcej tab', (tester) async {
    final settings = MockSettingsCubit();
    when(() => settings.state).thenReturn(const SettingsState(isLoading: false));
    when(settings.init).thenAnswer((_) async {});
    when(() => settings.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => settings.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<SettingsCubit>(() => settings);
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ustawienia'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SettingsView), findsOneWidget);
    expect(router.state.uri.path, '/more/settings');
    verify(settings.init).called(1);
  });

  testWidgets('Pierwsze uruchomienie covers the tabs', (tester) async {
    final onboarding = MockOnboardingCubit();
    when(() => onboarding.state).thenReturn(const OnboardingState(isLoading: false));
    when(onboarding.init).thenAnswer((_) async {});
    when(() => onboarding.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => onboarding.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<OnboardingCubit>(() => onboarding);
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Pierwsze uruchomienie')).dy,
      greaterThan(tester.getTopLeft(find.text('Konto')).dy),
    );
    await tester.tap(find.text('Pierwsze uruchomienie'));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingView), findsOneWidget);
    expect(router.state.uri.path, '/onboarding');
    expect(find.byType(NavigationBar), findsNothing);
    verify(onboarding.init).called(1);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/more');
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('moreLicenses is the last row and opens the licences inside the tab', (tester) async {
    // A phone: from 840 dp the licence page shows list and text side by side.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The real list is parsed on another isolate, which fake time never waits
    // for; its contents are checked in `test/licenses_test.dart`.
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    LicenseRegistry.addLicense(
      () => Stream.value(const LicenseEntryWithLineBreaks(['SQLCipher'], 'Licence text')),
    );
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Licencje')).dy,
      greaterThan(tester.getTopLeft(find.text('Pierwsze uruchomienie')).dy),
    );
    await tester.tap(find.text('Licencje'));
    await tester.pumpAndSettle();

    expect(find.byType(LicensePage), findsOneWidget);
    expect(router.state.uri.path, '/more/licenses');
    expect(find.text('Rewizyta'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('SQLCipher'));
    await tester.pumpAndSettle();
    expect(find.text('Licence text'), findsOneWidget);

    // System back: from the text to the list, then to the `moreTitle` tab.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/more/licenses');
    expect(find.text('Licence text'), findsNothing);
    expect(find.text('SQLCipher'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/more');
    expect(find.byType(LicensePage), findsNothing);
  });
}
