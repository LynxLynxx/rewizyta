import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/contacts_import/contacts_import_sheet.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_row_tile.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/pump_app.dart';

class MockContactsImportCubit()
    extends MockCubit<ContactsImportState>
    implements ContactsImportCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const jan = ContactsImportRowViewModel(
    phone: '+48601234567',
    name: 'Jan Kowalski',
    isInBook: false,
  );
  // A made-up number that is no Polish mobile.
  const anna = ContactsImportRowViewModel(
    phone: '+48100000001',
    name: 'Anna Nowak',
    isInBook: true,
  );
  const loaded = ContactsImportState(status: ContactsImportStatus.ready, rows: [anna, jan]);

  late MockContactsImportCubit cubit;
  late StreamController<ContactsImported> signals;

  setUp(() {
    cubit = MockContactsImportCubit();
    signals = StreamController<ContactsImported>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    when(cubit.submit).thenAnswer((_) async {});
    when(cubit.init).thenAnswer((_) async {});
  });

  tearDown(() => signals.close());

  Widget subject() => BlocProvider<ContactsImportCubit>.value(
    value: cubit,
    child: const Scaffold(body: ContactsImportSheetView()),
  );

  VoidCallback? mainButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

  testWidgets('shows a spinner and says it is loading', (tester) async {
    when(() => cubit.state).thenReturn(const ContactsImportState());

    await tester.pumpApp(subject());

    expect(find.text('Kontakty z telefonu'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Wczytuję kontakty z telefonu…'), findsOneWidget);
    expect(mainButton(tester), isNull);
  });

  testWidgets('a refused permission: the message, no list, no main button', (tester) async {
    when(() => cubit.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.denied));

    await tester.pumpApp(subject());

    expect(find.textContaining('Brak dostępu do kontaktów.'), findsOneWidget);
    expect(find.byType(ListView), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('a failed read: the error, no list, no main button', (tester) async {
    when(() => cubit.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.failed));

    await tester.pumpApp(subject());

    final error = find.text('Coś poszło nie tak');
    expect(
      tester.getTopLeft(error).dx,
      tester.getTopLeft(find.text('Zaznacz tylko klientów. Reszty nie ruszamy.')).dx,
    );
    expect(find.text('W telefonie nie ma kontaktów z numerem.'), findsNothing);
    expect(find.byType(ListView), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  for (final (name, state, message) in [
    ('loading', const ContactsImportState(), 'Wczytuję kontakty'),
    (
      'refused',
      const ContactsImportState(status: ContactsImportStatus.denied),
      'Brak dostępu do kontaktów.',
    ),
  ]) {
    testWidgets('$name on a small phone with large text scrolls to the end', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      when(() => cubit.state).thenReturn(state);

      await tester.pumpApp(subject());
      final scrollView = find.byType(SingleChildScrollView);
      await tester.drag(scrollView, const Offset(0, -3000));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        tester.getBottomLeft(find.textContaining(message)).dy,
        lessThanOrEqualTo(tester.getBottomLeft(scrollView).dy + 0.01),
      );
    });
  }

  testWidgets('no contact with a number: the hint, the message, a disabled button', (tester) async {
    when(() => cubit.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));

    await tester.pumpApp(subject());

    expect(find.text('Zaznacz tylko klientów. Reszty nie ruszamy.'), findsOneWidget);
    expect(find.text('W telefonie nie ma kontaktów z numerem.'), findsOneWidget);
    expect(find.text('Zaznacz kontakty'), findsOneWidget);
    expect(mainButton(tester), isNull);
  });

  testWidgets('a row ticks its contact; one in the book cannot be ticked', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    final semantics = tester.ensureSemantics();

    await tester.pumpApp(subject());

    expect(find.text('601 234 567'), findsOneWidget);
    expect(find.text('już w bazie'), findsOneWidget);
    expect(find.byKey(const ValueKey('+48601234567')), findsOneWidget);
    expect(
      tester.getSemantics(find.text('Jan Kowalski')),
      isSemantics(label: 'Jan Kowalski\n601 234 567', isChecked: false, hasTapAction: true),
    );

    await tester.tap(find.text('Anna Nowak'));
    verifyNever(() => cubit.toggle(any()));
    await tester.tap(find.text('601 234 567'));
    verify(() => cubit.toggle(jan.phone)).called(1);
    semantics.dispose();
  });

  testWidgets('the in-book tag sits to the right of the name and number', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    final tag = tester.getRect(find.text('już w bazie'));
    final number = tester.getRect(find.text('100 000 001'));
    expect(tag.left, greaterThan(number.right));
    expect(tag.top, lessThan(number.bottom));
  });

  testWidgets('on a small phone with large text the in-book tag goes under the number', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    when(() => cubit.state).thenReturn(loaded.copyWith(rows: [anna]));

    await tester.pumpApp(subject());
    await tester.scrollUntilVisible(
      find.text('już w bazie'),
      60,
      scrollable: find.byType(Scrollable).last,
    );

    expect(
      tester.getRect(find.text('już w bazie')).top,
      greaterThanOrEqualTo(tester.getRect(find.text('100 000 001')).bottom),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tick and the button follow the state', (tester) async {
    final states = emitStates(cubit, loaded);
    await tester.pumpApp(subject());

    states.add(loaded.copyWith(selected: {jan.phone}));
    await tester.pump();

    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.tap(find.text('Dodaj 1 kontakt'));
    verify(cubit.submit).called(1);

    states.add(loaded.copyWith(selected: {jan.phone}, saving: ContactsImportSaving.saving));
    await tester.pump();

    expect(mainButton(tester), isNull);
  });

  testWidgets('a failed import is said above the active button, and read aloud', (tester) async {
    final ticked = loaded.copyWith(selected: {jan.phone});
    final states = emitStates(cubit, ticked);
    final semantics = tester.ensureSemantics();
    final message = find.text('Nie udało się dodać klientów. Spróbuj jeszcze raz.');
    await tester.pumpApp(subject());
    expect(message, findsNothing);

    states.add(ticked.copyWith(saving: ContactsImportSaving.saving));
    await tester.pump();
    expect(message, findsNothing);

    states.add(ticked.copyWith(saving: ContactsImportSaving.failed));
    await tester.pump();

    expect(tester.getSemantics(message), isSemantics(isLiveRegion: true));
    expect(
      tester.widget<Text>(message).style?.color,
      Theme.of(tester.element(message)).colorScheme.error,
    );
    expect(
      tester.getBottomLeft(message).dy,
      lessThan(tester.getTopLeft(find.byType(FilledButton)).dy),
    );
    expect(mainButton(tester), isNotNull);
    semantics.dispose();
  });

  testWidgets('a tick rebuilds no row but its own', (tester) async {
    // copyWith keeps the rows list, as the cubit does.
    final states = emitStates(cubit, loaded);
    await tester.pumpApp(subject());
    final rebuilt = <String>[];

    try {
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget case ContactsImportRowTile(:final row)) rebuilt.add(row.name);
      };
      states.add(loaded.copyWith(selected: {jan.phone}));
      await tester.pump();
      states.add(loaded);
      await tester.pump();
    } finally {
      debugOnRebuildDirtyWidget = null;
    }

    expect(rebuilt, [jan.name, jan.name]);
  });

  for (final (count, label) in [
    (2, 'Dodaj 2 kontakty'),
    (5, 'Dodaj 5 kontaktów'),
    (22, 'Dodaj 22 kontakty'),
  ]) {
    testWidgets('the button reads "$label"', (tester) async {
      when(() => cubit.state).thenReturn(
        loaded.copyWith(selected: {for (var i = 0; i < count; i++) '+48100000${100 + i}'}),
      );

      await tester.pumpApp(subject());

      expect(find.text(label), findsOneWidget);
    });
  }

  testWidgets('a long book builds only the rows in view and keeps the button', (tester) async {
    when(() => cubit.state).thenReturn(
      loaded.copyWith(
        rows: [
          for (var i = 0; i < 500; i++)
            ContactsImportRowViewModel(
              phone: '+48100001${1000 + i}',
              name: 'Kontakt $i',
              isInBook: false,
            ),
        ],
      ),
    );

    await tester.pumpApp(subject());

    expect(tester.widgetList(find.byType(ContactsImportRowTile)).length, lessThan(30));
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump();
    expect(find.text('Kontakty z telefonu').hitTestable(), findsOneWidget);
    expect(find.text('Zaznacz kontakty').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('show', () {
    setUp(() {
      when(() => cubit.state).thenReturn(loaded);
      _TestDependencies().factory<ContactsImportCubit>(() => cubit);
    });

    tearDown(() => Dependencies.instance.reset);

    int? result;
    var isDone = false;

    Future<void> open(WidgetTester tester) async {
      result = null;
      isDone = false;
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await ContactsImportSheet.show(context);
                isDone = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    for (final (size, scale) in [
      (const Size(320, 568), 1.5),
      (const Size(320, 568), 2.0),
      (const Size(360, 800), 2.0),
      (const Size(640, 360), 1.0),
    ]) {
      testWidgets('$size at text scale $scale: the header scrolls away, rows can be ticked', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final rows = [
          for (var i = 0; i < 8; i++)
            ContactsImportRowViewModel(phone: '+4810000100$i', name: 'Kontakt $i', isInBook: false),
        ];
        when(() => cubit.state).thenReturn(loaded.copyWith(rows: rows));

        await open(tester);
        await tester.scrollUntilVisible(
          find.text('Kontakt 5').hitTestable(),
          60,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Kontakt 5'));

        verify(() => cubit.toggle(rows[5].phone)).called(1);
        expect(find.text('Kontakty z telefonu').hitTestable(), findsNothing);
        expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a failed import on a small phone with large text: message and button fit', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rows = [
        for (var i = 0; i < 8; i++)
          ContactsImportRowViewModel(phone: '+4810000100$i', name: 'Kontakt $i', isInBook: false),
      ];
      when(() => cubit.state).thenReturn(
        loaded.copyWith(
          rows: rows,
          selected: {rows.first.phone},
          saving: ContactsImportSaving.failed,
        ),
      );

      await open(tester);

      expect(find.textContaining('Nie udało się dodać klientów.').hitTestable(), findsOneWidget);
      expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      // The rows under the message can still be reached and ticked.
      await tester.scrollUntilVisible(
        find.text('Kontakt 1').hitTestable(),
        60,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Kontakt 1'));
      verify(() => cubit.toggle(rows[1].phone)).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a short list on a short sheet: the card ends with its rows', (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await open(tester);

      expect(tester.getSize(find.byType(Card)).height, lessThan(140));
    });

    testWidgets('loads, and completes with the number added', (tester) async {
      await open(tester);
      verify(cubit.init).called(1);

      signals.add(const ContactsImported(count: 3));
      await tester.pumpAndSettle();

      expect(find.byType(ContactsImportSheetView), findsNothing);
      expect(result, 3);
    });

    testWidgets('completes with null on Anuluj', (tester) async {
      await open(tester);

      await tester.tap(find.text('Anuluj'));
      await tester.pumpAndSettle();

      expect(isDone, isTrue);
      expect(result, isNull);
    });

    testWidgets('an import ending while the sheet closes leaves the opener', (tester) async {
      await open(tester);

      await tester.tap(find.text('Anuluj'));
      await tester.pump();
      signals.add(const ContactsImported(count: 3));
      await tester.pumpAndSettle();

      expect(find.text('open'), findsOneWidget);
      expect(result, isNull);
      expect(tester.takeException(), isNull);
    });
  });
}
