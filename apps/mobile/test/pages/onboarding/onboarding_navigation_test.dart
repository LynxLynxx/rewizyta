import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/clients/client_form_page.dart';
import 'package:rewizyta/pages/clients/clients_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/onboarding_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

import '../../helpers/pump_app.dart';

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

class MockClientsCubit() extends MockCubit<ClientsState> implements ClientsCubit;

class MockClientFormCubit() extends MockCubit<ClientFormState> implements ClientFormCubit;

class MockContactsImportCubit()
    extends MockCubit<ContactsImportState>
    implements ContactsImportCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

/// Where `onboardingStart` really lands, through the app's own router.
void main() {
  late MockOnboardingCubit onboarding;

  setUp(() {
    onboarding = MockOnboardingCubit();
    when(onboarding.init).thenAnswer((_) async {});
    when(() => onboarding.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => onboarding.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<OnboardingCubit>(() => onboarding);

    final clients = MockClientsCubit();
    when(() => clients.state).thenReturn(const ClientsState(status: ListStatus.ready));
    when(() => clients.errorStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies().factory<ClientsCubit>(() => clients);
  });

  tearDown(() => Dependencies.instance.reset);

  Future<GoRouter> pumpSourceStep(WidgetTester tester, OnboardingSource source) async {
    when(() => onboarding.state).thenReturn(
      OnboardingState(isLoading: false, step: OnboardingStep.source, source: source),
    );
    final router = AppRouterFactory.create(initialLocation: const OnboardingRoute().location);
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('an import lands on the Clients tab with the toast', (tester) async {
    final import = MockContactsImportCubit();
    final imported = StreamController<ContactsImported>.broadcast();
    addTearDown(imported.close);
    when(() => import.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));
    when(() => import.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => import.signalStream).thenAnswer((_) => imported.stream);
    when(import.init).thenAnswer((_) async {});
    _TestDependencies().factory<ContactsImportCubit>(() => import);
    final router = await pumpSourceStep(tester, OnboardingSource.contacts);

    await tester.tap(find.text('Zaczynamy'));
    await tester.pumpAndSettle();
    imported.add(const ContactsImported(count: 2));
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/clients');
    expect(find.byType(ClientsView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Dodano 2 klientów. Adresy uzupełnisz przy wizycie.'), findsOneWidget);
  });

  /// Starts manual entry; [signals] are the form cubit's.
  Future<GoRouter> pumpNewClientForm(
    WidgetTester tester, [
    Stream<ClientFormSaved> signals = const Stream.empty(),
  ]) async {
    final form = MockClientFormCubit();
    when(() => form.state).thenReturn(const ClientFormState());
    when(() => form.init(any())).thenAnswer((_) async {});
    when(() => form.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => form.signalStream).thenAnswer((_) => signals);
    _TestDependencies().factory<ClientFormCubit>(() => form);
    final router = await pumpSourceStep(tester, OnboardingSource.manual);

    // The form's spinner never settles.
    await tester.tap(find.text('Zaczynamy'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(router.state.uri.path, '/clients/new');
    expect(find.byType(ClientFormView), findsOneWidget);
    return router;
  }

  testWidgets('manual entry opens the form, and back lands on the Clients tab', (tester) async {
    final router = await pumpNewClientForm(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(router.state.uri.path, '/clients');
    expect(find.byType(ClientsView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('saving the first client lands on the Clients tab', (tester) async {
    final saved = StreamController<ClientFormSaved>.broadcast();
    addTearDown(saved.close);
    final router = await pumpNewClientForm(tester, saved.stream);

    saved.add(const ClientFormSaved(id: 'c1', created: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(router.state.uri.path, '/clients');
    expect(find.byType(ClientsView), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
