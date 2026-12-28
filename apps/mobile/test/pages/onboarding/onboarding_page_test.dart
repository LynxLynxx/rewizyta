import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/onboarding/onboarding_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/expect_field_wiring.dart';
import '../../helpers/pump_app.dart';

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

class MockGoRouter() extends Mock implements GoRouter;

void main() {
  const loaded = OnboardingState(isLoading: false);
  late MockOnboardingCubit cubit;
  late MockGoRouter router;
  late StreamController<Object> errors;
  late StreamController<OnboardingSignal> signals;

  setUp(() {
    cubit = MockOnboardingCubit();
    router = MockGoRouter();
    errors = StreamController<Object>.broadcast();
    signals = StreamController<OnboardingSignal>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    when(cubit.submit).thenAnswer((_) async {});
    when(cubit.skip).thenAnswer((_) async {});
  });

  tearDown(() async {
    await errors.close();
    await signals.close();
  });

  Widget view() => InheritedGoRouter(
    goRouter: router,
    child: BlocProvider<OnboardingCubit>.value(value: cubit, child: const OnboardingView()),
  );

  Future<void> pumpView(WidgetTester tester, OnboardingState state) async {
    when(() => cubit.state).thenReturn(state);
    await tester.pumpApp(view());
  }

  RawChip chip(WidgetTester tester, String label) =>
      tester.widget<RawChip>(find.widgetWithText(RawChip, label));

  FilledButton startButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Zaczynamy'));

  testWidgets('shows the trades unselected, and only skip is enabled', (tester) async {
    await pumpView(tester, loaded);

    expect(find.text('Dzień dobry. Zacznijmy od Ciebie.'), findsOneWidget);
    expect(find.text('Czym się zajmujesz'), findsOneWidget);
    for (final label in ['Kominiarz', 'Serwisant gazowy', 'Serwisant kotłów']) {
      expect(chip(tester, label).selected, isFalse);
    }
    expect(startButton(tester).onPressed, isNull);

    await tester.tap(find.text('Pomiń'));
    verify(cubit.skip).called(1);
  });

  testWidgets('a chip is at least 48 high, without the tap target padding', (tester) async {
    await pumpView(tester, loaded);

    final material = find.descendant(of: find.byType(RawChip).first, matching: find.byType(Ink));
    expect(tester.getSize(material).height, greaterThanOrEqualTo(48));
  });

  testWidgets('a tap on a chip toggles its trade', (tester) async {
    await pumpView(tester, loaded);

    await tester.tap(find.text('Serwisant gazowy'));

    verify(() => cubit.toggleTrade(TradeTemplate.gas)).called(1);
  });

  testWidgets('an owned trade stays selected and ignores taps', (tester) async {
    await pumpView(
      tester,
      const OnboardingState(
        isLoading: false,
        ownedTrades: {TradeTemplate.chimney},
        pickedTrades: {TradeTemplate.gas},
      ),
    );

    expect(chip(tester, 'Kominiarz').selected, isTrue);
    expect(chip(tester, 'Kominiarz').onSelected, isNull);
    expect(chip(tester, 'Kominiarz').isEnabled, isTrue);
    expect(chip(tester, 'Serwisant gazowy').selected, isTrue);
    expect(chip(tester, 'Serwisant gazowy').onSelected, isNotNull);

    await tester.tap(find.text('Kominiarz'));
    verifyNever(() => cubit.toggleTrade(TradeTemplate.chimney));

    await tester.tap(find.text('Zaczynamy'));
    verify(cubit.submit).called(1);
  });

  testWidgets('both buttons are disabled while saving', (tester) async {
    final states = emitStates(cubit, loaded);
    await tester.pumpApp(view());

    states.add(
      const OnboardingState(
        isLoading: false,
        isSaving: true,
        pickedTrades: {TradeTemplate.gas},
      ),
    );
    await tester.pump();

    expect(startButton(tester).onPressed, isNull);
    expect(
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Pomiń')).onPressed,
      isNull,
    );
  });

  testWidgets('finished opens Dziś', (tester) async {
    await pumpView(tester, loaded);

    signals.add(OnboardingSignal.finished);
    await tester.pump();

    verify(() => router.go('/today')).called(1);
  });

  testWidgets('an error is shown in a snackbar', (tester) async {
    await pumpView(tester, loaded);

    errors.add(const LocalizedCatalogNotSyncedException());
    // One frame delivers the error, the next shows the snackbar.
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
  });

  const withProfile = OnboardingState(
    isLoading: false,
    hasProfile: true,
    businessName: 'Kominiarstwo Testowe',
    ownerName: 'Anna',
    phone: '+48 601 234 567',
  );

  testWidgets('with a profile the hint and fields sit above the trades', (tester) async {
    await pumpView(tester, withProfile);

    final tops = [
      for (final text in [
        'Dzień dobry. Zacznijmy od Ciebie.',
        'Te dane trafią do podpisu w SMS-ach do klientów.',
        'Firma',
        'Imię i nazwisko',
        'Telefon do klientów',
        'Czym się zajmujesz',
      ])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.text('np. Kominiarstwo Nowak'), findsOneWidget);
    expect(find.text('600 000 000'), findsOneWidget);
    for (final field in find.byType(TextFormField).evaluate()) {
      expect(field.size!.height, greaterThanOrEqualTo(50));
    }
    await expectFieldWiring(tester, {
      'Kominiarstwo Testowe': (value) => cubit.update(businessName: value),
      'Anna': (value) => cubit.update(ownerName: value),
      '+48 601 234 567': (value) => cubit.update(phone: value),
    });
  });

  testWidgets('without a profile there are no fields', (tester) async {
    await pumpView(tester, loaded);

    expect(find.byType(TextFormField), findsNothing);
    for (final text in [
      'Te dane trafią do podpisu w SMS-ach do klientów.',
      'Firma',
      'Imię i nazwisko',
      'Telefon do klientów',
    ]) {
      expect(find.text(text), findsNothing);
    }
  });

  testWidgets('an invalid phone is said under its field', (tester) async {
    final states = emitStates(cubit, withProfile);
    await tester.pumpApp(view());

    states.add(withProfile.copyWith(error: const Optional(ProfileValidationError.phoneInvalid)));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(TextFormField).last,
        matching: find.text('Nieprawidłowy numer telefonu.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('after a failed trades read only skip works', (tester) async {
    await pumpView(
      tester,
      const OnboardingState(
        isLoading: false,
        tradesFailed: true,
        // A pick, so that only the flag keeps Start disabled.
        pickedTrades: {TradeTemplate.gas},
      ),
    );

    for (final label in ['Kominiarz', 'Serwisant gazowy', 'Serwisant kotłów']) {
      expect(chip(tester, label).onSelected, isNull);
    }
    await tester.tap(find.text('Serwisant gazowy'));
    verifyNever(() => cubit.toggleTrade(TradeTemplate.gas));
    expect(startButton(tester).onPressed, isNull);

    await tester.tap(find.text('Pomiń'));
    verify(cubit.skip).called(1);
  });
}
