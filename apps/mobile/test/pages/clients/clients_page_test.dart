import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/clients/clients_page.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

class MockClientsCubit() extends MockCubit<ClientsState> implements ClientsCubit;

class MockContactsImportCubit()
    extends MockCubit<ContactsImportState>
    implements ContactsImportCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const jan = ClientListItemViewModel(
    id: '1',
    name: 'Jan Kowalski',
    addressLabel: 'ul. Leśna 12, Nysa',
    phoneDigits: '48601234567',
  );
  const anna = ClientListItemViewModel(id: '2', name: 'Anna Nowak', addressLabel: null);

  late MockClientsCubit cubit;

  setUp(() {
    cubit = MockClientsCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
  });

  Widget subject() => BlocProvider<ClientsCubit>.value(value: cubit, child: const ClientsView());

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const ClientsState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a client with equipment shows its status, one without shows none', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientsState(
        status: ListStatus.ready,
        items: [
          ClientListItemViewModel(
            id: '1',
            name: 'Jan Kowalski',
            addressLabel: null,
            status: DueStatusViewModel(kind: DueStatusKind.soon, count: 5),
          ),
          anna,
        ],
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('za 5 dni'), findsOneWidget);
    expect(find.byType(DueStatusTag), findsOneWidget);
  });

  testWidgets('shows the empty message and no search when there are no clients', (tester) async {
    when(() => cubit.state).thenReturn(const ClientsState(status: ListStatus.ready));

    await tester.pumpApp(subject());

    expect(find.text('Nie masz jeszcze klientów.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('renders the count and one tile per client with its address', (tester) async {
    when(() => cubit.state)
        .thenReturn(const ClientsState(status: ListStatus.ready, items: [jan, anna]));

    await tester.pumpApp(subject());

    expect(find.text('2'), findsOneWidget);
    expect(find.text('Jan Kowalski'), findsOneWidget);
    expect(find.text('ul. Leśna 12, Nysa'), findsOneWidget);
    expect(find.text('Brak adresu'), findsOneWidget);
  });

  testWidgets('typing in the search field searches', (tester) async {
    when(() => cubit.state)
        .thenReturn(const ClientsState(status: ListStatus.ready, items: [jan, anna]));

    await tester.pumpApp(subject());
    await tester.enterText(find.byType(TextField), 'jan');

    verify(() => cubit.search('jan')).called(1);
  });

  testWidgets('a search that matches nobody says so', (tester) async {
    when(
      () => cubit.state,
    ).thenReturn(const ClientsState(status: ListStatus.ready, items: [jan], query: 'xyz'));

    await tester.pumpApp(subject());

    expect(find.text('Nikogo nie znaleziono.'), findsOneWidget);
    expect(find.textContaining('Szukasz: „xyz”.'), findsOneWidget);
    expect(find.text('Dodaj jako nowego klienta'), findsOneWidget);
    expect(find.text('Jan Kowalski'), findsNothing);
  });

  testWidgets('a client deleted on its card, out of signal since, comes back with Cofnij', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const ClientsState(status: ListStatus.ready, items: [jan]));
    when(() => cubit.restoreClient('1')).thenAnswer((_) async {});
    final router = GoRouter(
      initialLocation: const ClientsRoute().location,
      routes: [
        GoRoute(
          path: const ClientsRoute().location,
          builder: (context, state) => subject(),
          routes: [
            GoRoute(
              path: ':id',
              builder: (context, state) => TextButton(
                onPressed: () => context.pop(true),
                child: const Text('delete'),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    final connection = connectionCubit();
    await tester.pumpWidget(App(router: router, connection: connection));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jan Kowalski'));
    await tester.pumpAndSettle();
    when(() => connection.state)
        .thenReturn(const AppConnectionState(banner: ConnectionBanner.offline));
    await tester.tap(find.text('delete'));
    await tester.pumpAndSettle();

    expect(find.text('Usunięto klienta. Wyślemy, gdy wróci zasięg.'), findsOneWidget);
    await tester.tap(find.text('Cofnij'));
    verify(() => cubit.restoreClient('1')).called(1);
  });

  for (final items in [
    <ClientListItemViewModel>[],
    [jan],
  ]) {
    testWidgets('Import z kontaktów sits under Dodaj klienta (${items.length} clients)', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(ClientsState(status: ListStatus.ready, items: items));

      await tester.pumpApp(subject());

      final add = tester.getRect(find.widgetWithText(FilledButton, 'Dodaj klienta'));
      final import = tester.getRect(find.widgetWithText(OutlinedButton, 'Import z kontaktów'));
      expect(import.top, greaterThanOrEqualTo(add.bottom));
      expect(import.width, add.width);
    });
  }

  for (final (count, toast) in [
    (1, 'Dodano 1 klienta. Adresy uzupełnisz przy wizycie.'),
    (2, 'Dodano 2 klientów. Adresy uzupełnisz przy wizycie.'),
    (5, 'Dodano 5 klientów. Adresy uzupełnisz przy wizycie.'),
    (22, 'Dodano 22 klientów. Adresy uzupełnisz przy wizycie.'),
    (0, null),
    (null, null),
  ]) {
    testWidgets('the import sheet closed with $count says so', (tester) async {
      when(() => cubit.state).thenReturn(const ClientsState(status: ListStatus.ready));
      final import = MockContactsImportCubit();
      final signals = StreamController<ContactsImported>.broadcast();
      addTearDown(signals.close);
      when(() => import.state)
          .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));
      when(() => import.errorStream).thenAnswer((_) => const Stream.empty());
      when(() => import.signalStream).thenAnswer((_) => signals.stream);
      when(import.init).thenAnswer((_) async {});
      _TestDependencies().factory<ContactsImportCubit>(() => import);
      addTearDown(() => Dependencies.instance.reset);

      await tester.pumpApp(subject());
      await tester.tap(find.text('Import z kontaktów'));
      await tester.pumpAndSettle();
      expect(find.text('Kontakty z telefonu'), findsOneWidget);

      if (count == null) {
        await tester.tap(find.text('Anuluj'));
      } else {
        signals.add(ContactsImported(count: count));
      }
      await tester.pumpAndSettle();

      expect(find.text('Kontakty z telefonu'), findsNothing);
      expect(find.byType(SnackBar), toast == null ? findsNothing : findsOneWidget);
      if (toast != null) expect(find.text(toast), findsOneWidget);
    });
  }

  testWidgets('a failed read says so, keeps the buttons and hides search and count', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const ClientsState(status: ListStatus.failed));

    await tester.pumpApp(subject());

    expect(find.text('Nie udało się wczytać danych. Uruchom aplikację ponownie.'), findsOneWidget);
    expect(find.text('Nie masz jeszcze klientów.'), findsNothing);
    expect(find.text('Nikogo nie znaleziono.'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Dodaj klienta'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Import z kontaktów'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('0'), findsNothing);
  });
}
