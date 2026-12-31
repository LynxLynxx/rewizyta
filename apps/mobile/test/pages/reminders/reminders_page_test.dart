import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/reminders/reminders_page.dart';
import 'package:rewizyta/pages/settings/settings_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/more_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

class MockRemindersCubit() extends MockCubit<RemindersState> implements RemindersCubit;

class MockSettingsCubit() extends MockCubit<SettingsState> implements SettingsCubit;

class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  late MockRemindersCubit cubit;

  RemindersState ready({
    RemindersStatus status = RemindersStatus.active,
    String businessName = 'Kominy Nowak',
    String phone = '601 234 567',
    String template = 'Przeglad: {firma}, tel. {telefon}',
    bool isSaving = false,
  }) => RemindersState(
    screen: RemindersScreen.ready,
    isSaving: isSaving,
    settings: RemindersSettingsViewModel(
      status: status,
      offsetsDays: const [14, 1],
      template: template,
      businessName: businessName,
      phone: phone,
      paidUntil: DateTime.utc(2026, 11, 30),
    ),
  );

  Future<void> pump(WidgetTester tester, RemindersState state) async {
    when(() => cubit.state).thenReturn(state);
    await tester.pumpApp(
      BlocProvider<RemindersCubit>.value(value: cubit, child: const RemindersView()),
    );
  }

  setUp(() {
    cubit = MockRemindersCubit();
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.setEnabled(enabled: any(named: 'enabled'))).thenAnswer((_) async {});
  });

  tearDown(() => Dependencies.instance.reset);

  Finder statusLines() => find.textContaining(RegExp('Wysyłamy|Wyłączone|Brakuje|Okres'));

  testWidgets('S238: a spinner while loading', (tester) async {
    await pump(tester, const RemindersState());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(statusLines(), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('S238: a failed read', (tester) async {
    await pump(tester, const RemindersState(screen: RemindersScreen.failed));

    expect(
      find.text('Nie udało się wczytać danych. Uruchom aplikację ponownie.'),
      findsOneWidget,
    );
    expect(statusLines(), findsNothing);
  });

  testWidgets('S238: no profile on the phone', (tester) async {
    await pump(tester, const RemindersState(screen: RemindersScreen.noProfile));

    expect(find.text('Ustawienia nie dotarły na telefon.'), findsOneWidget);
    expect(find.textContaining('Pojawią się po pierwszym pobraniu'), findsOneWidget);
    expect(statusLines(), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('S238: active shows the title, switch, offsets, date, preview, button', (
    tester,
  ) async {
    await pump(tester, ready());

    expect(find.text('Przypomnienia SMS'), findsOneWidget);
    expect(find.text('Wysyłaj automatycznie'), findsOneWidget);
    expect(find.text('14 dni, 1 dzień przed terminem przeglądu'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('Wysyłamy do 30.11.2026 włącznie.'), findsOneWidget);
    expect(find.text('Przeglad: Kominy Nowak, tel. 601 234 567'), findsOneWidget);
    expect(find.textContaining('Skróć'), findsNothing);
    expect(find.text('Zmień w Ustawieniach'), findsOneWidget);
  });

  testWidgets('S238: off', (tester) async {
    await pump(tester, ready(status: RemindersStatus.off));

    expect(find.text('Wyłączone. Klienci nie dostaną przypomnień.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('S238: missing details names the missing fields', (tester) async {
    for (final (name, phone, fields) in [
      ('', '601 234 567', 'Firma'),
      ('Kominy', '', 'Telefon do klientów'),
      ('', '', 'Firma, Telefon do klientów'),
    ]) {
      await pump(
        tester,
        ready(status: RemindersStatus.missingDetails, businessName: name, phone: phone),
      );

      expect(
        find.text('Brakuje: $fields. Bez tego przypomnienia nie wyjdą.'),
        findsOneWidget,
      );
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('S238: the period ended', (tester) async {
    await pump(tester, ready(status: RemindersStatus.periodEnded));

    expect(
      find.text('Okres wysyłania się skończył. Przypomnienia nie wychodzą.'),
      findsOneWidget,
    );
  });

  testWidgets('the preview warns about a text of more than three SMS', (tester) async {
    await pump(tester, ready(template: 'a' * 500));

    final card = tester.widget<SmsPreviewCard>(find.byType(SmsPreviewCard));
    expect(card.preview.isTooLong, isTrue);
  });

  testWidgets('S238: the screen follows the state while it is open', (tester) async {
    final states = StreamController<RemindersState>();
    addTearDown(states.close);
    whenListen(
      cubit,
      states.stream,
      initialState: const RemindersState(screen: RemindersScreen.noProfile),
    );
    await tester.pumpApp(
      BlocProvider<RemindersCubit>.value(value: cubit, child: const RemindersView()),
    );
    expect(find.text('Ustawienia nie dotarły na telefon.'), findsOneWidget);

    states.add(ready());
    await tester.pumpAndSettle();
    expect(find.text('Wysyłamy do 30.11.2026 włącznie.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    states.add(ready(status: RemindersStatus.off));
    await tester.pumpAndSettle();
    expect(find.text('Wyłączone. Klienci nie dostaną przypomnień.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('S239: a tap on the switch calls the cubit', (tester) async {
    await pump(tester, ready());

    await tester.tap(find.byType(Switch));
    await tester.pump();

    verify(() => cubit.setEnabled(enabled: false)).called(1);
    // Still what the state says, not what was tapped.
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('S239: the switch is disabled while saving', (tester) async {
    await pump(tester, ready(isSaving: true));

    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    await tester.tap(find.byType(Switch));

    verifyNever(() => cubit.setEnabled(enabled: any(named: 'enabled')));
  });

  testWidgets('S239: the More tab opens the screen, and the button opens Settings', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(ready());
    final settings = MockSettingsCubit();
    when(() => settings.state).thenReturn(const SettingsState(isLoading: false));
    when(settings.init).thenAnswer((_) async {});
    when(() => settings.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => settings.signalStream).thenAnswer((_) => const Stream.empty());
    _TestDependencies()
      ..factory<RemindersCubit>(() => cubit)
      ..factory<SettingsCubit>(() => settings);
    final router = AppRouterFactory.create(initialLocation: const MoreRoute().location);
    addTearDown(router.dispose);

    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
    // The first row of the tab.
    expect(
      tester.getTopLeft(find.text('Przypomnienia SMS')).dy,
      lessThan(tester.getTopLeft(find.text('Usługi i cykle')).dy),
    );
    await tester.tap(find.text('Przypomnienia SMS'));
    await tester.pumpAndSettle();

    expect(find.byType(RemindersView), findsOneWidget);
    expect(router.state.uri.path, '/more/reminders');
    expect(find.byType(NavigationBar), findsOneWidget);
    verify(cubit.init).called(1);

    await tester.tap(find.text('Zmień w Ustawieniach'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsView), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(RemindersView), findsOneWidget);
    expect(find.byType(SettingsView), findsNothing);
  });
}
