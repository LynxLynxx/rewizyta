import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/onboarding/onboarding_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/expect_field_wiring.dart';
import '../../helpers/pump_app.dart';

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

class MockGoRouter() extends Mock implements GoRouter;

class MockCatalogService() extends Mock implements CatalogService;

class MockProfileService() extends Mock implements ProfileService;

class MockAccountService() extends Mock implements AccountService;

class MockCallerCardRoleService() extends Mock implements CallerCardRoleService;

class MockContactsService() extends Mock implements ContactsService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockContactsImportCubit()
    extends MockCubit<ContactsImportState>
    implements ContactsImportCubit;

/// Registers into the get_it instance that `Dependencies` resolves from;
/// `register*` is protected to subclasses.
class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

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
    when(cubit.requestCallerCard).thenAnswer((_) async {});
    when(cubit.refreshCallerCard).thenAnswer((_) async {});
    when(cubit.openCallerCardSettings).thenAnswer((_) async {});
    when(() => cubit.answerAnalytics(granted: any(named: 'granted'))).thenAnswer((_) async {});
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
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Dalej'));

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

    await tester.tap(find.text('Dalej'));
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

  testWidgets('skip is disabled while loading', (tester) async {
    await pumpView(tester, const OnboardingState());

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

  const source = OnboardingState(
    isLoading: false,
    ownedTrades: {TradeTemplate.gas},
    step: OnboardingStep.source,
  );

  /// The progress bars' colours, left to right.
  List<Color?> bars(WidgetTester tester) => [
    for (final container in tester.widgetList<Container>(
      find.byWidgetPredicate(
        (widget) => widget is Container && widget.constraints?.maxHeight == 4,
      ),
    ))
      (container.decoration! as BoxDecoration).color,
  ];

  testWidgets('both steps show two bars and which step this is', (tester) async {
    final states = emitStates(cubit, loaded);
    await tester.pumpApp(view());
    final theme = AppTheme.light();
    final accent = theme.extension<AppColors>()!.accent;

    expect(find.text('KROK 1 Z 2'), findsOneWidget);
    expect(bars(tester), [accent, theme.colorScheme.outlineVariant]);

    states.add(source);
    await tester.pump();

    expect(find.text('KROK 2 Z 2'), findsOneWidget);
    expect(bars(tester), [accent, accent]);
  });

  testWidgets('the second step asks where the clients come from', (tester) async {
    await pumpView(tester, source);

    for (final text in [
      'Skąd weźmiemy klientów?',
      'Wystarczy imię i telefon. Adresy uzupełnisz przy wizytach.',
      'Z kontaktów w telefonie',
      'Zaznaczysz, kto jest klientem',
      'Wpiszę ręcznie',
      'Po jednym, przy okazji wizyt',
      'Zaczynamy',
      'Wstecz',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('Pomiń'), findsNothing);
    expect(find.byType(RawChip), findsNothing);

    await tester.tap(find.text('Wpiszę ręcznie'));
    verify(() => cubit.selectSource(OnboardingSource.manual)).called(1);

    await tester.tap(find.text('Wstecz'));
    verify(cubit.back).called(1);
  });

  testWidgets('a screen reader hears which choice is selected', (tester) async {
    final semantics = tester.ensureSemantics();
    final states = emitStates(cubit, source);
    await tester.pumpApp(view());

    const contacts = 'Z kontaktów w telefonie\nZaznaczysz, kto jest klientem';
    const manual = 'Wpiszę ręcznie\nPo jednym, przy okazji wizyt';
    Matcher choice(String label, {required bool selected}) => isSemantics(
      label: label,
      isButton: true,
      isSelected: selected,
      hasTapAction: true,
    );
    expect(
      tester.getSemantics(find.text('Z kontaktów w telefonie')),
      choice(contacts, selected: true),
    );
    expect(tester.getSemantics(find.text('Wpiszę ręcznie')), choice(manual, selected: false));

    states.add(source.copyWith(source: OnboardingSource.manual));
    await tester.pump();

    expect(
      tester.getSemantics(find.text('Z kontaktów w telefonie')),
      choice(contacts, selected: false),
    );
    expect(tester.getSemantics(find.text('Wpiszę ręcznie')), choice(manual, selected: true));
    semantics.dispose();
  });

  testWidgets('system back leaves the second step for the first', (tester) async {
    await pumpView(tester, source);

    await tester.binding.handlePopRoute();

    verify(cubit.back).called(1);
  });

  testWidgets('back on the first step keeps what was typed', (tester) async {
    final states = emitStates(cubit, withProfile);
    await tester.pumpApp(view());

    states.add(withProfile.copyWith(step: OnboardingStep.source));
    await tester.pump();
    expect(find.byType(TextFormField), findsNothing);
    states.add(withProfile);
    await tester.pump();

    for (final text in ['Kominiarstwo Testowe', 'Anna', '+48 601 234 567']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('a double tap on back does not skip the first run', (tester) async {
    final states = emitStates(cubit, source);
    await tester.pumpApp(view());
    final position = tester.getCenter(find.text('Wstecz'));

    await tester.tapAt(position);
    states.add(loaded);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(find.text('Pomiń')), position);
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 100));

    verify(cubit.back).called(1);
    verifyNever(cubit.skip);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(position);
    verify(cubit.skip).called(1);
  });

  testWidgets('a double tap on next does not open the import sheet', (tester) async {
    final import = MockContactsImportCubit();
    when(() => import.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));
    when(() => import.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => import.signalStream).thenAnswer((_) => const Stream.empty());
    when(import.init).thenAnswer((_) async {});
    _TestDependencies().factory<ContactsImportCubit>(() => import);
    addTearDown(() => Dependencies.instance.reset);
    final states = emitStates(cubit, loaded.copyWith(pickedTrades: {TradeTemplate.gas}));
    await tester.pumpApp(view());
    final position = tester.getCenter(find.text('Dalej'));

    await tester.tapAt(position);
    states.add(source);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(find.text('Zaczynamy')), position);
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 100));

    verify(cubit.submit).called(1);
    expect(find.text('Kontakty z telefonu'), findsNothing);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(position);
    await tester.pumpAndSettle();
    expect(find.text('Kontakty z telefonu'), findsOneWidget);
  });

  testWidgets('an import result under a newer route does not navigate', (tester) async {
    final import = MockContactsImportCubit();
    when(() => import.state)
        .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));
    when(() => import.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => import.signalStream).thenAnswer((_) => const Stream.empty());
    when(import.init).thenAnswer((_) async {});
    _TestDependencies().factory<ContactsImportCubit>(() => import);
    addTearDown(() => Dependencies.instance.reset);
    await pumpView(tester, source);
    await tester.tap(find.text('Zaczynamy'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.text('Kontakty z telefonu')))
      ..pop(2)
      ..push(MaterialPageRoute<void>(builder: (context) => const Scaffold()));
    await tester.pumpAndSettle();

    verifyNever(() => router.go(any()));
  });

  testWidgets('with manual entry, start opens the new-client form', (tester) async {
    await pumpView(tester, source.copyWith(source: OnboardingSource.manual));

    await tester.tap(find.text('Zaczynamy'));
    await tester.pump();

    verify(() => router.go('/clients/new')).called(1);
  });

  for (final (count, toast) in [
    (2, 'Dodano 2 klientów. Adresy uzupełnisz przy wizycie.'),
    (0, null),
    (null, null),
  ]) {
    testWidgets('with contacts, the import sheet closed with $count', (tester) async {
      final import = MockContactsImportCubit();
      final imported = StreamController<ContactsImported>.broadcast();
      addTearDown(imported.close);
      when(() => import.state)
          .thenReturn(const ContactsImportState(status: ContactsImportStatus.ready));
      when(() => import.errorStream).thenAnswer((_) => const Stream.empty());
      when(() => import.signalStream).thenAnswer((_) => imported.stream);
      when(import.init).thenAnswer((_) async {});
      _TestDependencies().factory<ContactsImportCubit>(() => import);
      addTearDown(() => Dependencies.instance.reset);
      await pumpView(tester, source);

      await tester.tap(find.text('Zaczynamy'));
      await tester.pumpAndSettle();
      expect(find.text('Kontakty z telefonu'), findsOneWidget);

      if (count == null) {
        await tester.tap(find.text('Anuluj'));
      } else {
        imported.add(ContactsImported(count: count));
      }
      await tester.pumpAndSettle();

      expect(find.text('Kontakty z telefonu'), findsNothing);
      if (count == null) {
        verifyNever(() => router.go(any()));
        expect(find.text('Skąd weźmiemy klientów?'), findsOneWidget);
      } else {
        verify(() => router.go('/clients')).called(1);
      }
      expect(find.byType(SnackBar), toast == null ? findsNothing : findsOneWidget);
      if (toast != null) expect(find.text(toast), findsOneWidget);
    });
  }

  const promo = OnboardingState(
    isLoading: false,
    hasProfile: true,
    ownedTrades: {TradeTemplate.gas},
    step: OnboardingStep.promo,
  );
  const code = 'REWI-2222-2222';

  FilledButton useButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Użyj kodu'));

  TextButton skipButton(WidgetTester tester) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Pomiń'));

  testWidgets('S262: the promo step asks for the code', (tester) async {
    await pumpView(tester, promo);

    for (final text in [
      'Masz kod z listy oczekujących?',
      'Z kodem przypomnienia SMS są darmowe przez 90 dni od dziś. Możesz go też wpisać później: Więcej, Pierwsze uruchomienie.',
      'Kod',
      'np. REWI-7K3M-9QZT',
      'Użyj kodu',
      'Pomiń',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(useButton(tester).onPressed, isNull);
    await expectFieldWiring(tester, {'': (value) => cubit.update(promoCode: value)});

    await tester.tap(find.text('Pomiń'));
    verify(cubit.next).called(1);
    verifyNever(cubit.skip);
  });

  testWidgets('S262: a typed code is sent, and a running call blocks the step', (tester) async {
    final semantics = tester.ensureSemantics();
    when(cubit.redeem).thenAnswer((_) async {});
    final states = emitStates(cubit, promo.copyWith(promoCode: code));
    await tester.pumpApp(view());

    await tester.tap(find.text('Użyj kodu'));
    verify(cubit.redeem).called(1);

    states.add(promo.copyWith(promoCode: code, isSaving: true));
    await tester.pump();

    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Użyj kodu'), findsOneWidget);
    expect(skipButton(tester).onPressed, isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(find.text(code), findsOneWidget);
    semantics.dispose();
  });

  for (final (refusal, text) in [
    (PromoRefusal.unknownCode, 'Nie znamy tego kodu. Sprawdź, czy jest dobrze wpisany.'),
    (PromoRefusal.codeUsed, 'Ten kod został już wykorzystany.'),
    (PromoRefusal.unconfirmed, 'Najpierw potwierdź swój adres: kliknij link w mailu z kodem.'),
    (PromoRefusal.accountRedeemed, 'Na tym koncie użyto już kodu. Drugi nie zadziała.'),
    (PromoRefusal.rateLimited, 'Za dużo prób. Spróbuj za godzinę.'),
  ]) {
    testWidgets('S262: ${refusal.name} stands under the field', (tester) async {
      final states = emitStates(cubit, promo);
      await tester.pumpApp(view());

      states.add(promo.copyWith(promo: PromoRefused(refusal)));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: find.byType(TextFormField), matching: find.text(text)),
        findsOneWidget,
      );
    });
  }

  testWidgets('S262: the result replaces the field with its date and buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    final states = emitStates(cubit, promo.copyWith(promoCode: code));
    await tester.pumpApp(view());

    states.add(promo.copyWith(promo: PromoRedeemed(DateTime.utc(2027, 3, 31))));
    await tester.pumpAndSettle();

    const done = 'Kod działa. Przypomnienia masz do 31.03.2027.';
    expect(tester.getSemantics(find.text(done)), isSemantics(label: done, isLiveRegion: true));
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Użyj kodu'), findsNothing);
    expect(find.text('Pomiń'), findsNothing);
    // The buttons changed places: past the tap guard.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Dalej'));
    verify(cubit.next).called(1);
    await tester.tap(find.text('Wstecz'));
    verify(cubit.back).called(1);
    semantics.dispose();
  });

  testWidgets('a tap meant for the old button does not leave as the result arrives', (
    tester,
  ) async {
    when(cubit.redeem).thenAnswer((_) async {});
    final states = emitStates(cubit, promo.copyWith(promoCode: code));
    await tester.pumpApp(view());
    final use = tester.getCenter(find.text('Użyj kodu'));
    final skip = tester.getCenter(find.text('Pomiń'));

    states.add(promo.copyWith(promo: PromoRedeemed(DateTime.utc(2027, 3, 31))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getCenter(find.text('Dalej')), use);
    expect(tester.getCenter(find.text('Wstecz')), skip);
    await tester.tapAt(use);
    await tester.tapAt(skip);

    verifyNever(cubit.next);
    verifyNever(cubit.back);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(use);
    verify(cubit.next).called(1);
  });

  testWidgets('a long refusal wraps on a narrow phone instead of being cut off', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpView(tester, promo.copyWith(promo: const PromoRefused(PromoRefusal.unknownCode)));
    await tester.pumpAndSettle();

    final error = tester.renderObject<RenderParagraph>(
      find.text('Nie znamy tego kodu. Sprawdź, czy jest dobrze wpisany.'),
    );
    expect(error.didExceedMaxLines, isFalse);
  });

  testWidgets('the keyboard neither corrects nor learns the code', (tester) async {
    await pumpView(tester, promo);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
  });

  testWidgets('S262: with a profile the steps are counted to three', (tester) async {
    final states = emitStates(cubit, withProfile);
    await tester.pumpApp(view());

    expect(find.text('KROK 1 Z 3'), findsOneWidget);
    expect(bars(tester), hasLength(3));
    states.add(promo);
    await tester.pump();
    expect(find.text('KROK 2 Z 3'), findsOneWidget);
    states.add(promo.copyWith(step: OnboardingStep.source));
    await tester.pump();
    expect(find.text('KROK 3 Z 3'), findsOneWidget);
  });

  testWidgets('S262: system back leaves the promo step for the one before', (tester) async {
    await pumpView(tester, promo);

    await tester.binding.handlePopRoute();

    verify(cubit.back).called(1);
  });

  testWidgets('S263: offline the code cannot be sent but the step can be left', (tester) async {
    when(cubit.redeem).thenAnswer((_) async {});
    final connection = connectionCubit();
    final connections = emitStates(
      connection,
      const AppConnectionState(banner: ConnectionBanner.offline),
    );
    final states = emitStates(cubit, promo.copyWith(promoCode: code));
    when(cubit.next).thenAnswer((_) => states.add(promo.copyWith(step: OnboardingStep.source)));
    await tester.pumpApp(view(), connection: connection);

    expect(useButton(tester).onPressed, isNull);
    expect(find.text('Wymaga internetu.'), findsOneWidget);

    connections.add(const AppConnectionState());
    await tester.pump();
    expect(find.text('Wymaga internetu.'), findsNothing);
    await tester.tap(find.text('Użyj kodu'));
    verify(cubit.redeem).called(1);

    connections.add(const AppConnectionState(banner: ConnectionBanner.offline));
    await tester.pump();
    await tester.tap(find.text('Pomiń'));
    await tester.pump();
    expect(find.text('Skąd weźmiemy klientów?'), findsOneWidget);
  });

  const caller = OnboardingState(
    isLoading: false,
    hasProfile: true,
    callerCardAccess: CallerCardAccess.off,
    step: OnboardingStep.callerCard,
  );
  const enable = 'Włącz kartę';
  const settings = 'Otwórz ustawienia telefonu';
  const contactsButton = 'Zezwól na kontakty';
  const refusedText =
      'Karta jest wyłączona. Możesz ją włączyć też w ustawieniach telefonu, w aplikacjach domyślnych.';
  const noContactsText =
      'Karta jest włączona, ale nie pokaże klientów zapisanych w kontaktach telefonu.';
  const onText = 'Karta jest włączona.';

  testWidgets('S286: the step explains the card; off asks for it or skips', (tester) async {
    await pumpView(tester, caller);

    for (final text in [
      'Zobacz, kto dzwoni',
      'Gdy zadzwoni klient, pokażemy jego nazwisko, termin, urządzenia, ostatnią wizytę i adres. Także na zablokowanym telefonie.',
      'Android zapyta o rozpoznawanie połączeń i o kontakty. Bez kontaktów karta nie pokaże klientów zapisanych w telefonie. Wrócisz tu później: Więcej, Pierwsze uruchomienie.',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    for (final text in [refusedText, noContactsText, onText, settings, contactsButton]) {
      expect(find.text(text), findsNothing);
    }
    await tester.tap(find.text(enable));
    verify(cubit.requestCallerCard).called(1);
    await tester.tap(find.text('Pomiń'));
    verify(cubit.next).called(1);
    verifyNever(cubit.skip);
  });

  for (final (name, state, text, button, primary, second) in [
    (
      'refused',
      caller.copyWith(callerCardRefused: true),
      refusedText,
      settings,
      enable,
      'Pomiń',
    ),
    (
      'without contacts',
      caller.copyWith(callerCardAccess: CallerCardAccess.withoutContacts),
      noContactsText,
      contactsButton,
      'Dalej',
      'Wstecz',
    ),
    (
      'on',
      caller.copyWith(callerCardAccess: CallerCardAccess.on),
      onText,
      settings,
      'Dalej',
      'Wstecz',
    ),
  ]) {
    testWidgets('S286: $name shows its text and buttons and is read out', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpView(tester, state);

      expect(tester.getSemantics(find.text(text)), isSemantics(label: text, isLiveRegion: true));
      expect(find.text(primary), findsOneWidget);
      await tester.tap(find.text(button));
      if (button == contactsButton) {
        verify(cubit.requestCallerCard).called(1);
        verifyNever(cubit.openCallerCardSettings);
      } else {
        verify(cubit.openCallerCardSettings).called(1);
        verifyNever(cubit.requestCallerCard);
      }
      await tester.tap(find.text(primary));
      await tester.tap(find.text(second));
      if (primary == enable) {
        verify(cubit.requestCallerCard).called(1);
        verify(cubit.next).called(1);
      } else {
        verify(cubit.next).called(1);
        verify(cubit.back).called(1);
      }
      semantics.dispose();
    });

    testWidgets('S286: $name, an open dialog disables every button', (tester) async {
      await pumpView(tester, state.copyWith(isSaving: true));

      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
      expect(tester.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);
    });
  }

  testWidgets('S286: a tap meant for the old button is swallowed as the access changes', (
    tester,
  ) async {
    final states = emitStates(cubit, caller);
    await tester.pumpApp(view());
    final primary = tester.getCenter(find.text(enable));

    states.add(caller.copyWith(callerCardAccess: CallerCardAccess.withoutContacts));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(primary);
    await tester.tap(find.text(contactsButton), warnIfMissed: false);
    verifyNever(cubit.next);
    verifyNever(cubit.requestCallerCard);

    await tester.pump(const Duration(milliseconds: 300));
    states.add(caller.copyWith(callerCardAccess: CallerCardAccess.on));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text(settings), warnIfMissed: false);
    verifyNever(cubit.openCallerCardSettings);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(settings));
    verify(cubit.openCallerCardSettings).called(1);
  });

  for (final (permission, opens) in [
    (ContactsPermission.blocked, true),
    (ContactsPermission.refused, false),
  ]) {
    testWidgets('S383: the contacts button, ${permission.name}', (tester) async {
      final catalog = MockCatalogService();
      final profiles = MockProfileService();
      final role = MockCallerCardRoleService();
      final contacts = MockContactsService();
      when(catalog.watchTrades).thenAnswer((_) => Stream.value(const []));
      when(profiles.watch).thenAnswer((_) => Stream.value(null));
      when(role.access).thenAnswer((_) async => CallerCardAccess.withoutContacts);
      when(role.request).thenAnswer((_) async => CallerCardAccess.withoutContacts);
      when(contacts.requestPermissionAgain).thenAnswer((_) async => permission);
      when(contacts.openPermissionSettings).thenAnswer((_) async {});
      final consent = MockAnalyticsConsentService();
      when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
      final real = OnboardingCubit(
        catalog,
        profiles,
        MockAccountService(),
        role,
        contacts,
        consent,
      );
      addTearDown(real.close);
      await real.init();
      real.next();
      await tester.pumpApp(
        InheritedGoRouter(
          goRouter: router,
          child: BlocProvider<OnboardingCubit>.value(value: real, child: const OnboardingView()),
        ),
      );

      await tester.tap(find.text(contactsButton));
      await tester.pumpAndSettle();

      verify(contacts.requestPermissionAgain).called(1);
      if (opens) {
        verify(contacts.openPermissionSettings).called(1);
      } else {
        verifyNever(contacts.openPermissionSettings);
      }
    });
  }

  testWidgets('S286: skip opens the source step', (tester) async {
    final states = emitStates(cubit, caller);
    when(cubit.next).thenAnswer((_) => states.add(caller.copyWith(step: OnboardingStep.source)));
    await tester.pumpApp(view());

    await tester.tap(find.text('Pomiń'));
    await tester.pump();

    expect(find.text('Skąd weźmiemy klientów?'), findsOneWidget);
  });

  testWidgets('S286: a resume reads the access again', (tester) async {
    await pumpView(tester, caller);

    // The listener asserts each step, so go through every state, out and back.
    const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);

    verify(cubit.refreshCallerCard).called(1);
  });

  testWidgets('S286: the card step is counted, with and without the promo code', (tester) async {
    final states = emitStates(cubit, caller);
    await tester.pumpApp(view());

    expect(find.text('KROK 3 Z 4'), findsOneWidget);
    expect(bars(tester), hasLength(4));
    states.add(caller.copyWith(hasProfile: false));
    await tester.pump();
    expect(find.text('KROK 2 Z 3'), findsOneWidget);
  });

  testWidgets('no step count while loading, with its space kept', (tester) async {
    final states = emitStates(cubit, const OnboardingState());
    await tester.pumpApp(view());

    // Laid out, but neither painted nor hit.
    expect(find.text('KROK 1 Z 2').hitTestable(), findsNothing);
    final top = tester.getTopLeft(find.byType(SingleChildScrollView)).dy;
    states.add(loaded);
    await tester.pump();

    expect(find.text('KROK 1 Z 2').hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(find.byType(SingleChildScrollView)).dy, top);
  });

  const question = OnboardingState(
    isLoading: false,
    hasProfile: true,
    ownedTrades: {TradeTemplate.gas},
    asksAnalytics: true,
    step: OnboardingStep.analytics,
  );
  const title = 'Czy możemy zbierać statystyki użycia?';
  const agree = 'Zgadzam się';
  const refuse = 'Nie zgadzam się';

  testWidgets('S346: the question, with two answers of one kind and width', (tester) async {
    await pumpView(tester, question);

    for (final text in [
      title,
      'Zobaczymy na przykład, że dodano klienta albo zapisano wizytę. Statystyki są powiązane z Twoim kontem, ale nie ma w nich danych Twoich klientów. Bez Twojej zgody nie wyślemy żadnych statystyk. Odpowiedź zmienisz w: Więcej → Konto.',
      agree,
      refuse,
      'Pomiń',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byType(FilledButton), findsNothing);
    final answers = [
      for (final label in [agree, refuse]) find.widgetWithText(OutlinedButton, label),
    ];
    expect(tester.getSize(answers.first), tester.getSize(answers.last));
    expect(
      tester.getTopLeft(answers.first).dy,
      lessThan(tester.getTopLeft(answers.last).dy),
    );
    expect(tester.widget<OutlinedButton>(answers.first).style, isNull);
    expect(tester.widget<OutlinedButton>(answers.last).style, isNull);
    expect(tester.widget<OutlinedButton>(answers.first).autofocus, isFalse);
    expect(tester.widget<OutlinedButton>(answers.last).autofocus, isFalse);

    await tester.tap(find.text(agree));
    verify(() => cubit.answerAnalytics(granted: true)).called(1);
    await tester.tap(find.text(refuse));
    verify(() => cubit.answerAnalytics(granted: false)).called(1);
    await tester.tap(find.text('Pomiń'));
    verify(cubit.next).called(1);
    verifyNever(cubit.skip);
  });

  testWidgets('S346: all three buttons are disabled while saving', (tester) async {
    await pumpView(tester, question.copyWith(isSaving: true));

    for (final button in tester.widgetList<OutlinedButton>(find.byType(OutlinedButton))) {
      expect(button.onPressed, isNull);
    }
    expect(find.byType(OutlinedButton), findsNWidgets(2));
    expect(skipButton(tester).onPressed, isNull);
  });

  testWidgets('S346: the question is one more step', (tester) async {
    final states = emitStates(cubit, question);
    await tester.pumpApp(view());

    expect(find.text('KROK 3 Z 4'), findsOneWidget);
    expect(bars(tester), hasLength(4));
    states.add(question.copyWith(step: OnboardingStep.source));
    await tester.pump();
    expect(find.text('KROK 4 Z 4'), findsOneWidget);
  });

  testWidgets('S347: a failed write shows a snackbar and the step stays', (tester) async {
    await pumpView(tester, question);

    // What a failed database write becomes; the default handler would hide it.
    errors.add(LocalizedException.create(Exception('disk')));
    await tester.pump();
    await tester.pump();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(title), findsOneWidget);
  });
}
