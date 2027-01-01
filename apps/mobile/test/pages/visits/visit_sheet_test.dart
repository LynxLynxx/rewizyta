import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta/pages/visits/widgets/visit_form_fields.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/expect_field_wiring.dart';
import '../../helpers/pump_app.dart';

class MockVisitFormCubit() extends MockCubit<VisitFormState> implements VisitFormCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const chimney = ClientEquipmentViewModel(
    id: 'e1',
    status: DueStatusViewModel(kind: DueStatusKind.overdue, count: 3),
    serviceType: ServiceTypeViewModel(id: 's1', cycleMonths: 12, name: 'Komin'),
    label: 'w kuchni',
  );
  const boiler = ClientEquipmentViewModel(
    id: 'e2',
    status: DueStatusViewModel(kind: DueStatusKind.none),
    serviceType: ServiceTypeViewModel(id: 's2', cycleMonths: 12, name: 'Kocioł'),
  );
  const loaded = VisitFormState(
    isLoading: false,
    equipment: [chimney, boiler],
    ticked: {'e1'},
    date: '04.11.2026',
    nextDueLabel: '04.11.2027',
  );

  late MockVisitFormCubit cubit;
  late StreamController<VisitFormSignal> signals;

  setUp(() {
    cubit = MockVisitFormCubit();
    signals = StreamController<VisitFormSignal>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    when(cubit.save).thenAnswer((_) async {});
  });

  tearDown(() => signals.close());

  Widget subject() => BlocProvider<VisitFormCubit>.value(
    value: cubit,
    child: const Scaffold(body: VisitSheetView()),
  );

  testWidgets('shows a spinner while loading', (tester) async {
    when(() => cubit.state).thenReturn(const VisitFormState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a chip per piece of equipment, ticked as the state says', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    final chips = tester.widgetList<FilterChip>(find.byType(FilterChip)).toList();
    expect(chips.map((chip) => chip.selected), [true, false]);
    expect(find.text('Komin · w kuchni'), findsOneWidget);
    expect(find.text('04.11.2026'), findsOneWidget);
    expect(find.text('04.11.2027'), findsOneWidget);

    await tester.tap(find.text('Kocioł'));
    verify(() => cubit.toggle('e2')).called(1);
  });

  testWidgets('each field shows its value and updates the cubit', (tester) async {
    when(() => cubit.state).thenReturn(loaded.copyWith(price: '180', note: 'Ciąg dobry'));

    await tester.pumpApp(subject());

    await expectFieldWiring(tester, {
      '04.11.2026': (value) => cubit.update(date: value),
      '180': (value) => cubit.update(price: value),
      'Ciąg dobry': (value) => cubit.update(note: value),
    });
  });

  testWidgets('S450: the note takes its limit', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    final limited = find.descendant(
      of: find.byType(VisitNoteField),
      matching: find.byType(LimitedField),
    );
    expect(tester.widget<LimitedField>(limited).limit, TextLimits.note);
  });

  testWidgets('the spinner, the chips and Zapisz follow the next state', (tester) async {
    final states = emitStates(cubit, const VisitFormState());
    await tester.pumpApp(subject());
    Iterable<bool> ticks() =>
        tester.widgetList<FilterChip>(find.byType(FilterChip)).map((chip) => chip.selected);
    VoidCallback? save() => tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

    states.add(loaded);
    await tester.pump();

    expect(ticks(), [true, false]);
    expect(save(), isNotNull);

    states.add(loaded.copyWith(ticked: {}));
    await tester.pump();

    expect(ticks(), [false, false]);
    expect(save(), isNull);
  });

  testWidgets('shows the field errors and keeps Zapisz off', (tester) async {
    when(() => cubit.state).thenReturn(
      const VisitFormState(
        isLoading: false,
        date: '31.02.2026',
        dateError: LastVisitError.invalid,
        price: 'abc',
        isPriceInvalid: true,
      ),
    );

    await tester.pumpApp(subject());

    expect(find.text('Wpisz datę jak 14.10.2025.'), findsOneWidget);
    expect(find.text('Wpisz kwotę jak 180 albo 180,50.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
  });

  for (final (isOffline, toast) in [
    (false, 'Zapisano wizytę.'),
    (true, 'Zapisano wizytę. Wyślemy, gdy wróci zasięg.'),
  ]) {
    testWidgets('Zapisz saves, and the saved signal closes the sheet (offline: $isOffline)', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(loaded);
      // The card's Scaffold, which the snackbar shows on.
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (sheetContext) => BlocProvider<VisitFormCubit>.value(
                  value: cubit,
                  child: const VisitSheetView(),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        connection: connectionCubit(
          AppConnectionState(banner: isOffline ? ConnectionBanner.offline : ConnectionBanner.none),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Zapisz'));
      verify(cubit.save).called(1);

      signals.add(VisitFormSignal.saved);
      await tester.pumpAndSettle();

      expect(find.byType(VisitSheetView), findsNothing);
      expect(find.text(toast), findsOneWidget);
    });
  }

  testWidgets('a new visit has no delete', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    expect(find.text('Zapisz wizytę'), findsOneWidget);
    expect(find.text('Usuń wizytę'), findsNothing);
  });

  testWidgets('a stored visit can be deleted, and the signal pops with true', (tester) async {
    when(() => cubit.state).thenReturn(
      const VisitFormState(
        isLoading: false,
        isEditing: true,
        equipment: [chimney],
        ticked: {'e1'},
        date: '02.10.2026',
        price: '180,50',
      ),
    );
    when(cubit.delete).thenAnswer((_) async {});
    bool? result;
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => BlocProvider<VisitFormCubit>.value(
                value: cubit,
                child: const VisitSheetView(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Wizyta'), findsOneWidget);
    expect(find.text('180,50'), findsOneWidget);
    await tester.ensureVisible(find.text('Usuń wizytę'));
    await tester.tap(find.text('Usuń wizytę'));
    verify(cubit.delete).called(1);

    signals.add(VisitFormSignal.deleted);
    await tester.pumpAndSettle();

    expect(find.byType(VisitSheetView), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('a save ending while the sheet closes leaves the opener', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    Object? result;
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => BlocProvider<VisitFormCubit>.value(
                value: cubit,
                child: const VisitSheetView(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(VisitSheetView), findsOneWidget);
    signals.add(VisitFormSignal.saved);
    await tester.pumpAndSettle();

    expect(find.byType(VisitSheetView), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(find.text(tester.element(find.text('open')).l10n.visitSaved), findsOneWidget);
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a delete ending while the sheet closes leaves the opener', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    Object? result;
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => BlocProvider<VisitFormCubit>.value(
                value: cubit,
                child: const VisitSheetView(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(VisitSheetView), findsOneWidget);
    signals.add(VisitFormSignal.deleted);
    await tester.pumpAndSettle();

    expect(find.byType(VisitSheetView), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  group('show', () {
    setUp(() {
      when(() => cubit.state).thenReturn(loaded);
      when(
        () => cubit.init('c1', appointmentId: 'a1'),
      ).thenAnswer((_) async {});
      _TestDependencies().factory<VisitFormCubit>(() => cubit);
    });

    tearDown(() => Dependencies.instance.reset);

    testWidgets('opens on the root navigator and names the booking', (tester) async {
      final nested = GlobalKey<NavigatorState>();
      await tester.pumpApp(
        Navigator(
          key: nested,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (context) => TextButton(
              onPressed: () => VisitSheet.show(context, clientId: 'c1', appointmentId: 'a1'),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(VisitSheetView), findsOneWidget);
      // The nested navigator (a tab's) has nothing pushed on it.
      expect(nested.currentState!.canPop(), isFalse);
      verify(() => cubit.init('c1', appointmentId: 'a1')).called(1);
    });
  });
}
