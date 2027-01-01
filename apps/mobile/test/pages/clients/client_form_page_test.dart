import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/clients/client_form_page.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_fields.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/expect_field_wiring.dart';
import '../../helpers/pump_app.dart';

class MockClientFormCubit() extends MockCubit<ClientFormState> implements ClientFormCubit;

void main() {
  late MockClientFormCubit cubit;

  setUpAll(
    () => registerFallbackValue(const ClientFormEquipmentRow(rowKey: 0, serviceTypeId: '')),
  );

  setUp(() {
    cubit = MockClientFormCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
  });

  Widget subject() =>
      BlocProvider<ClientFormCubit>.value(value: cubit, child: const ClientFormView());

  final save = find.widgetWithText(FilledButton, 'Zapisz klienta');

  testWidgets('a new form has its title and a disabled save', (tester) async {
    when(() => cubit.state).thenReturn(const ClientFormState());

    await tester.pumpApp(subject());

    expect(find.text('Nowy klient'), findsOneWidget);
    expect(find.text('Imię i nazwisko albo nazwa'), findsOneWidget);
    await tester.scrollUntilVisible(save, 200, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  for (final (created, isOffline, toast) in [
    (true, false, 'Dodano klienta.'),
    (false, false, 'Zapisano.'),
    (true, true, 'Dodano klienta. Wyślemy, gdy wróci zasięg.'),
    (false, true, 'Zapisano. Wyślemy, gdy wróci zasięg.'),
  ]) {
    testWidgets('the saved signal closes the form with "$toast"', (tester) async {
      final signals = StreamController<ClientFormSaved>.broadcast();
      addTearDown(signals.close);
      when(() => cubit.state).thenReturn(const ClientFormState());
      when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (context, state) => const Scaffold()),
          GoRoute(path: '/form', builder: (context, state) => subject()),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        App(
          router: router,
          connection: connectionCubit(
            AppConnectionState(
              banner: isOffline ? ConnectionBanner.offline : ConnectionBanner.none,
            ),
          ),
        ),
      );
      final popped = router.push<String>('/form');
      await tester.pumpAndSettle();

      signals.add(ClientFormSaved(id: '1', created: created));
      await tester.pumpAndSettle();

      expect(find.byType(ClientFormView), findsNothing);
      expect(await popped, created ? '1' : null);
      expect(find.text(toast), findsOneWidget);
    });
  }

  testWidgets('a save ending while the page closes leaves the one under it', (tester) async {
    final signals = StreamController<ClientFormSaved>.broadcast();
    addTearDown(signals.close);
    when(() => cubit.state).thenReturn(const ClientFormState());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Scaffold()),
        GoRoute(
          path: '/under',
          builder: (context, state) => const Scaffold(body: Text('under')),
        ),
        GoRoute(path: '/page', builder: (context, state) => subject()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    unawaited(router.push('/under'));
    await tester.pumpAndSettle();
    final popped = router.push<String>('/page');
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(ClientFormView), findsOneWidget);
    signals.add(const ClientFormSaved(id: '1', created: true));
    await tester.pumpAndSettle();

    expect(find.byType(ClientFormView), findsNothing);
    expect(find.text('under'), findsOneWidget);
    expect(await popped, isNull);
    expect(find.text(tester.element(find.text('under')).l10n.clientAdded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('S450: the note, the address and the name take their limits', (tester) async {
    when(() => cubit.state).thenReturn(const ClientFormState());
    await tester.pumpApp(subject());

    for (final (field, limit) in [
      (ClientFormNameField, TextLimits.name),
      (ClientFormAddressField, TextLimits.address),
      (ClientFormNoteField, TextLimits.note),
    ]) {
      await tester.scrollUntilVisible(
        find.byType(field),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final limited = find.descendant(of: find.byType(field), matching: find.byType(LimitedField));
      expect(tester.widget<LimitedField>(limited).limit, limit);
    }
  });

  testWidgets('S452: a longer stored note opens whole and loses only what is deleted', (
    tester,
  ) async {
    final note = 'a' * (TextLimits.note + 100);
    when(() => cubit.state).thenReturn(ClientFormState(isEditing: true, note: note));

    await tester.pumpApp(subject());
    final field = find.widgetWithText(TextFormField, note);
    await tester.scrollUntilVisible(field, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(field, note.substring(1));

    verify(() => cubit.update(note: note.substring(1))).called(1);
  });

  testWidgets('an edit shows the loaded fields and saves through the cubit', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientFormState(isEditing: true, name: 'Jan', phone: '601 234 567', town: 'Nysa'),
    );
    when(cubit.save).thenAnswer((_) async {});

    await tester.pumpApp(subject());

    expect(find.text('Edycja klienta'), findsOneWidget);
    expect(find.text('601 234 567'), findsOneWidget);
    expect(find.text('Nysa'), findsOneWidget);
    await tester.scrollUntilVisible(save, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(save);
    verify(cubit.save).called(1);
  });

  /// Tall enough for the lazy list to build the whole form.
  void useTallScreen(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('each field shows its value and updates the cubit', (tester) async {
    useTallScreen(tester);
    when(() => cubit.state).thenReturn(
      const ClientFormState(
        name: 'Jan Kowalski',
        phone: '601 234 567',
        addressLine: 'Polna 3',
        postalCode: '48-300',
        town: 'Nysa',
        note: 'Pies',
        equipment: [
          ClientFormEquipmentRow(
            rowKey: 7,
            serviceTypeId: 's1',
            label: 'w kuchni',
            lastVisit: '14.10.2025',
          ),
        ],
      ),
    );

    await tester.pumpApp(subject());

    await expectFieldWiring(tester, {
      'Jan Kowalski': (value) => cubit.update(name: value),
      '601 234 567': (value) => cubit.update(phone: value),
      'Polna 3': (value) => cubit.update(addressLine: value),
      '48-300': (value) => cubit.update(postalCode: value),
      'Nysa': (value) => cubit.update(town: value),
      'w kuchni': (value) => cubit.updateEquipment(7, label: value),
      '14.10.2025': (value) => cubit.updateEquipment(7, lastVisit: value),
      'Pies': (value) => cubit.update(note: value),
    });
  });

  testWidgets('S450: the equipment label takes the limit of a name', (tester) async {
    useTallScreen(tester);
    when(() => cubit.state).thenReturn(
      const ClientFormState(
        equipment: [ClientFormEquipmentRow(rowKey: 7, serviceTypeId: 's1')],
      ),
    );

    await tester.pumpApp(subject());

    final label = tester.element(find.byType(ClientFormView)).l10n.clientFormEquipmentLabel;
    final limited = find.byWidgetPredicate(
      (widget) => widget is LimitedField && widget.label == label,
    );
    expect(tester.widget<LimitedField>(limited).limit, TextLimits.name);
  });

  testWidgets('S464: the switch under the phone shows the state and updates the cubit', (
    tester,
  ) async {
    useTallScreen(tester);
    final states = emitStates(cubit, const ClientFormState());
    await tester.pumpApp(subject());
    final l10n = tester.element(find.byType(ClientFormView)).l10n;
    final tile = find.widgetWithText(SwitchListTile, l10n.clientFormReminders);

    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(find.text(l10n.clientFormRemindersHint), findsOneWidget);
    final top = tester.getTopLeft(tile).dy;
    expect(top, greaterThan(tester.getTopLeft(find.byType(ClientFormPhoneField)).dy));
    expect(top, lessThan(tester.getTopLeft(find.byType(ClientFormAddressField)).dy));

    await tester.tap(tile);
    verify(() => cubit.update(remindersEnabled: false)).called(1);

    states.add(const ClientFormState(remindersEnabled: false));
    await tester.pump();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
  });

  testWidgets('a name and a phone enable the save', (tester) async {
    final states = emitStates(cubit, const ClientFormState());
    await tester.pumpApp(subject());
    await tester.scrollUntilVisible(save, 200, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    states.add(const ClientFormState(name: 'Jan', phone: '601 234 567'));
    await tester.pump();

    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  });

  testWidgets('a keystroke emission does not rebuild the other fields', (tester) async {
    final states = emitStates(cubit, const ClientFormState());

    await tester.pumpApp(subject());
    // A rebuilt form or field would hand the tree a new widget.
    final form = tester.widget(find.byType(ListView));
    final phone = tester.widget(find.byType(TextFormField).at(1));
    states.add(const ClientFormState(name: 'Jan'));
    await tester.pump();

    expect(tester.widget(find.byType(ListView)), same(form));
    expect(tester.widget(find.byType(TextFormField).at(1)), same(phone));
  });

  testWidgets('a rejected phone shows under the phone field', (tester) async {
    when(() => cubit.state).thenReturn(
      const ClientFormState(name: 'Jan', phone: '123', error: ClientValidationError.phoneInvalid),
    );

    await tester.pumpApp(subject());

    expect(find.text('Nieprawidłowy numer telefonu.'), findsOneWidget);
  });

  group('Wybierz z kontaktów', () {
    final pick = find.widgetWithText(OutlinedButton, 'Wybierz z kontaktów');

    testWidgets('a new form offers it and tapping asks the cubit', (tester) async {
      when(() => cubit.state).thenReturn(const ClientFormState());
      when(cubit.pickContact).thenAnswer((_) async {});

      await tester.pumpApp(subject());
      await tester.tap(pick);

      verify(cubit.pickContact).called(1);
    });

    testWidgets('an edit does not offer it', (tester) async {
      when(() => cubit.state).thenReturn(const ClientFormState(isEditing: true, name: 'Jan'));

      await tester.pumpApp(subject());

      expect(pick, findsNothing);
    });

    testWidgets('the picked contact replaces what was typed', (tester) async {
      // Synchronous, so the state reaches the page before the pump draws.
      final states = StreamController<ClientFormState>.broadcast(sync: true);
      addTearDown(states.close);
      whenListen(cubit, states.stream, initialState: const ClientFormState(name: 'Ja'));

      await tester.pumpApp(subject());
      expect(find.text('Ja'), findsOneWidget);
      states.add(
        const ClientFormState(name: 'Jan Kowalski', phone: '+48 601 234 567', fieldsVersion: 1),
      );
      await tester.pump();

      expect(find.text('Ja'), findsNothing);
      expect(find.text('Jan Kowalski'), findsOneWidget);
      expect(find.text('+48 601 234 567'), findsOneWidget);
    });
  });

  testWidgets('shows a spinner while an edit loads', (tester) async {
    when(() => cubit.state).thenReturn(const ClientFormState(isEditing: true, isLoading: true));

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  group('equipment', () {
    const yearly = ServiceTypeViewModel(id: 's1', name: 'Komin', cycleMonths: 12);
    const quarterly = ServiceTypeViewModel(id: 's2', name: 'Kocioł', cycleMonths: 3);
    const row = ClientFormEquipmentRow(rowKey: 0, serviceTypeId: 's1');
    const form = ClientFormState(serviceTypes: [yearly, quarterly], equipment: [row]);
    final lastVisit = find.widgetWithText(TextFormField, 'dd.mm.rrrr');

    Future<void> pumpForm(WidgetTester tester, ClientFormState state) async {
      when(() => cubit.state).thenReturn(state);
      await tester.pumpApp(subject());
    }

    Future<void> scrollTo(WidgetTester tester, Finder finder) async {
      await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.pump();
    }

    testWidgets('a row shows its chips and the hint for an empty date', (tester) async {
      await pumpForm(tester, form);

      await scrollTo(tester, find.text('Komin'));
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Komin')).selected, isTrue);
      expect(
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Kocioł')).selected,
        isFalse,
      );
      await scrollTo(tester, find.textContaining('Nie pamiętasz?'));
      expect(find.textContaining('Nie pamiętasz?'), findsOneWidget);
    });

    testWidgets('picking a chip and typing go to the cubit by row', (tester) async {
      await pumpForm(tester, form);

      await scrollTo(tester, find.text('Kocioł'));
      await tester.tap(find.text('Kocioł'));
      verify(() => cubit.updateEquipment(0, serviceTypeId: 's2')).called(1);

      await scrollTo(tester, lastVisit);
      await tester.enterText(lastVisit, '14.10.2025');
      verify(() => cubit.updateEquipment(0, lastVisit: '14.10.2025')).called(1);
    });

    testWidgets('a date shows the next due date and its status', (tester) async {
      await pumpForm(
        tester,
        form.copyWith(
          equipment: const [
            ClientFormEquipmentRow(
              rowKey: 0,
              serviceTypeId: 's1',
              lastVisit: '14.10.2025',
              nextDueLabel: '14.10.2026',
              status: DueStatusViewModel(kind: DueStatusKind.overdue, count: 21),
            ),
          ],
        ),
      );

      await scrollTo(tester, find.text('14.10.2026'));
      expect(find.text('Następny przegląd'), findsOneWidget);
      expect(find.text('po terminie 21 dni'), findsOneWidget);
    });

    testWidgets('a bad date says why instead of the hint', (tester) async {
      await pumpForm(
        tester,
        form.copyWith(
          equipment: const [
            ClientFormEquipmentRow(
              rowKey: 0,
              serviceTypeId: 's1',
              lastVisit: '14.10',
              lastVisitError: LastVisitError.invalid,
            ),
          ],
        ),
      );

      await scrollTo(tester, find.text('Wpisz datę jak 14.10.2025.'));
      expect(find.textContaining('Nie pamiętasz?'), findsNothing);
    });

    testWidgets('a saved last visit is read-only', (tester) async {
      await pumpForm(
        tester,
        form.copyWith(
          equipment: const [
            ClientFormEquipmentRow(
              rowKey: 0,
              serviceTypeId: 's1',
              id: 'e1',
              lastVisit: '14.10.2025',
              isLastVisitLocked: true,
            ),
          ],
        ),
      );

      final field = find.widgetWithText(TextFormField, '14.10.2025');
      await scrollTo(tester, field);
      expect(
        tester
            .widget<TextField>(find.descendant(of: field, matching: find.byType(TextField)))
            .readOnly,
        isTrue,
      );
    });

    testWidgets('a removed row takes its text with it', (tester) async {
      useTallScreen(tester);
      const first = ClientFormEquipmentRow(rowKey: 0, serviceTypeId: 's1', label: 'AAA');
      const second = ClientFormEquipmentRow(rowKey: 1, serviceTypeId: 's1', label: 'BBB');
      final states = emitStates(cubit, form.copyWith(equipment: const [first, second]));
      await tester.pumpApp(subject());

      states.add(form.copyWith(equipment: const [second]));
      await tester.pump();

      expect(find.text('AAA'), findsNothing);
      expect(find.text('BBB'), findsOneWidget);
    });

    testWidgets('Dodaj urządzenie adds through the cubit', (tester) async {
      await pumpForm(tester, form);

      final add = find.text('Dodaj urządzenie');
      await scrollTo(tester, add);
      await tester.tap(add);
      verify(cubit.addEquipment).called(1);
    });

    testWidgets('without a service type there is nothing to add', (tester) async {
      await pumpForm(tester, const ClientFormState());

      expect(find.text('Dodaj urządzenie'), findsNothing);
    });

    testWidgets('removing a row offers an undo that puts it back', (tester) async {
      await pumpForm(tester, form);

      final remove = find.text('Usuń urządzenie');
      await scrollTo(tester, remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      verify(() => cubit.removeEquipment(0)).called(1);
      expect(find.text('Usunięto urządzenie.'), findsOneWidget);

      await tester.tap(find.text('Cofnij'));
      verify(() => cubit.restoreEquipment(row, 0)).called(1);
    });
  });
}
