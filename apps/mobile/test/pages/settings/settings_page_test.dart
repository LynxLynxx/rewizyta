import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/settings/settings_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

class MockSettingsCubit() extends MockCubit<SettingsState> implements SettingsCubit;

void main() {
  late MockSettingsCubit cubit;
  late StreamController<SettingsSignal> signals;

  const loaded = SettingsState(
    isLoading: false,
    hasProfile: true,
    businessName: 'Kominiarstwo Testowe',
    ownerName: 'Anna',
    phone: '+48601234567',
    template: 'Dzień dobry {imie}, {usluga} {termin}. {firma}',
    offsets: [30, 7],
    workStart: '08:00',
    workEnd: '16:00',
    slotsPerDay: '4',
    slotMinutes: '60',
    travelSpeed: '40',
  );

  setUp(() {
    cubit = MockSettingsCubit();
    signals = StreamController<SettingsSignal>.broadcast(sync: true);
    addTearDown(signals.close);
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
  });

  Widget subject() => BlocProvider<SettingsCubit>.value(value: cubit, child: const SettingsView());

  final save = find.widgetWithText(FilledButton, 'Zapisz ustawienia');

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(finder);
    await tester.pump();
  }

  testWidgets('shows a spinner while the profile loads', (tester) async {
    when(() => cubit.state).thenReturn(const SettingsState());

    await tester.pumpApp(subject());

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('says so when the profile has not reached the phone', (tester) async {
    when(() => cubit.state).thenReturn(const SettingsState(isLoading: false));

    await tester.pumpApp(subject());

    expect(find.text('Ustawienia nie dotarły na telefon.'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('shows the profile in its fields and writes edits through the cubit', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());

    final fields = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(fields.at(0)).initialValue, 'Kominiarstwo Testowe');
    expect(tester.widget<TextFormField>(fields.at(1)).initialValue, 'Anna');
    expect(tester.widget<TextFormField>(fields.at(2)).initialValue, '+48601234567');

    await tester.enterText(fields.at(0), 'Nowa firma');
    verify(() => cubit.update(businessName: 'Nowa firma')).called(1);
    await tester.enterText(fields.at(1), 'Ewa');
    verify(() => cubit.update(ownerName: 'Ewa')).called(1);
    await tester.enterText(fields.at(2), '+48 601 234 567');
    verify(() => cubit.update(phone: '+48 601 234 567')).called(1);
  });

  testWidgets('previews the template and counts its SMS', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());
    await scrollTo(tester, find.text('Tak zobaczy to klient'));

    expect(
      find.text('Dzień dobry Jan, przegląd kominiarski 14.10.2026. Kominiarstwo Testowe'),
      findsOneWidget,
    );
    // Polish letters make it UCS-2: 70 characters to an SMS.
    expect(find.textContaining('1 SMS'), findsOneWidget);
  });

  testWidgets('a placeholder chip adds it to the template', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());
    await scrollTo(tester, find.widgetWithText(ActionChip, '{telefon}'));
    await tester.tap(find.widgetWithText(ActionChip, '{telefon}'));

    verify(() => cubit.addPlaceholder('telefon')).called(1);
  });

  testWidgets('offsets are chips, and a saved odd one is offered too', (tester) async {
    when(() => cubit.state).thenReturn(loaded.copyWith(offsets: [30, 10]));

    await tester.pumpApp(subject());
    await scrollTo(tester, find.text('10 dni'));

    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, '30 dni')).selected, isTrue);
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, '10 dni')).selected, isTrue);
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, '7 dni')).selected, isFalse);
    expect(find.widgetWithText(FilterChip, '1 dzień'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, '7 dni'));
    verify(() => cubit.toggleOffset(7)).called(1);
  });

  testWidgets('planner fields write through the cubit', (tester) async {
    when(() => cubit.state).thenReturn(loaded);

    await tester.pumpApp(subject());
    await scrollTo(tester, find.text('Średnia prędkość dojazdu (km/h)'));

    final speed = find.byType(TextFormField).last;
    expect(tester.widget<TextFormField>(speed).initialValue, '40');
    await tester.enterText(speed, '50');
    verify(() => cubit.update(travelSpeed: '50')).called(1);
    final minutes = find.widgetWithText(TextFormField, '60');
    await tester.enterText(minutes, '45');
    verify(() => cubit.update(slotMinutes: '45')).called(1);
  });

  testWidgets('shows the service verdict under the field it belongs to', (tester) async {
    when(() => cubit.state)
        .thenReturn(loaded.copyWith(error: const Optional(ProfileValidationError.phoneInvalid)));

    await tester.pumpApp(subject());

    expect(find.text('Nieprawidłowy numer telefonu.'), findsOneWidget);
  });

  testWidgets('shows the hours verdict under the two hour fields', (tester) async {
    when(() => cubit.state)
        .thenReturn(loaded.copyWith(error: const Optional(ProfileValidationError.hoursInvalid)));

    await tester.pumpApp(subject());
    await scrollTo(tester, find.text('Koniec pracy'));

    expect(find.textContaining('godzin'), findsOneWidget);
  });

  testWidgets('save is off until the numbers parse', (tester) async {
    when(() => cubit.state).thenReturn(loaded.copyWith(slotsPerDay: ''));

    await tester.pumpApp(subject());
    await scrollTo(tester, save);

    expect(tester.widget<FilledButton>(save).onPressed, isNull);
  });

  testWidgets('save goes through the cubit', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    when(() => cubit.save()).thenAnswer((_) async {});

    await tester.pumpApp(subject());
    await scrollTo(tester, save);
    await tester.tap(save);

    verify(() => cubit.save()).called(1);
  });

  testWidgets('a saved signal confirms and closes the screen', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Więcej')),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) =>
              BlocProvider<SettingsCubit>.value(value: cubit, child: const SettingsView()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    unawaited(router.push('/settings'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsOneWidget);

    signals.add(SettingsSignal.saved);
    await tester.pumpAndSettle();

    expect(find.byType(SettingsView), findsNothing);
    expect(find.text('Zapisano.'), findsOneWidget);
  });
}
