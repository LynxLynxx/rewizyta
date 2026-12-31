import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/clients/client_detail_page.dart';
import 'package:rewizyta/pages/clients/clients_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/idle_account_cubit.dart';
import '../../helpers/pump_app.dart';

class MockClientsCubit() extends MockCubit<ClientsState> implements ClientsCubit;

class MockClientDetailCubit() extends MockCubit<ClientDetailState> implements ClientDetailCubit;

/// The page tests render one state each; these check that the selectors of the
/// list and the card follow the next one.
void main() {
  testWidgets('the client list follows the loaded clients and the query', (tester) async {
    const jan = ClientListItemViewModel(id: '1', name: 'Jan', addressLabel: null);
    const anna = ClientListItemViewModel(id: '2', name: 'Anna', addressLabel: null);
    final states = StreamController<ClientsState>.broadcast();
    addTearDown(states.close);
    final cubit = MockClientsCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    whenListen(cubit, states.stream, initialState: const ClientsState());

    await tester.pumpApp(
      BlocProvider<ClientsCubit>.value(value: cubit, child: const ClientsView()),
    );
    states.add(const ClientsState(status: ListStatus.ready, items: [jan, anna]));
    await tester.pump();

    expect(find.text('2'), findsOneWidget);
    expect(find.text('Jan'), findsOneWidget);
    expect(find.text('Anna'), findsOneWidget);

    states.add(const ClientsState(status: ListStatus.ready, items: [jan, anna], query: 'ann'));
    await tester.pump();

    expect(find.text('Jan'), findsNothing);
    expect(find.text('Anna'), findsOneWidget);
  });

  testWidgets('the search text survives the list emptying and filling again', (tester) async {
    const anna = ClientListItemViewModel(id: '2', name: 'Anna', addressLabel: null);
    const searched = ClientsState(status: ListStatus.ready, items: [anna], query: 'ann');
    final states = StreamController<ClientsState>.broadcast();
    addTearDown(states.close);
    final cubit = MockClientsCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    whenListen(cubit, states.stream, initialState: searched);

    await tester.pumpApp(
      BlocProvider<ClientsCubit>.value(value: cubit, child: const ClientsView()),
    );
    // The only client is deleted, then restored with Cofnij.
    // One pump delivers the state, the next draws it.
    states.add(searched.copyWith(items: const []));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextFormField), findsNothing);
    states.add(searched);
    await tester.pump();
    await tester.pump();

    expect(find.widgetWithText(TextField, 'ann'), findsOneWidget);
  });

  testWidgets('the card, Edytuj and Zapisz wizytę appear when the client loads', (tester) async {
    final states = StreamController<ClientDetailState>.broadcast();
    addTearDown(states.close);
    final cubit = MockClientDetailCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
    whenListen(cubit, states.stream, initialState: const ClientDetailState());

    await tester.pumpApp(
      MultiBlocProvider(
        providers: [
          BlocProvider<ClientDetailCubit>.value(value: cubit),
          BlocProvider<AccountCubit>.value(value: idleAccountCubit()),
        ],
        child: const ClientDetailView(),
      ),
    );
    states.add(
      const ClientDetailState(
        client: ClientDetailViewModel(
          id: 'c1',
          name: 'Jan',
          phone: null,
          phoneLabel: null,
          addressLabel: null,
          note: null,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Jan'), findsOneWidget);
    expect(find.text('Edytuj'), findsOneWidget);
    expect(find.text('Zapisz wizytę'), findsOneWidget);
  });
}
