import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/settings/settings_page.dart';
import 'package:rewizyta/pages/settings/widgets/settings_home_address_field.dart';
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

  testWidgets('previews the template in plain letters and counts the shown text', (tester) async {
    when(() => cubit.state).thenReturn(
      loaded.copyWith(template: 'Dzień dobry {imie}, {usluga} – {termin}. Zapraszam. {firma}'),
    );

    await tester.pumpApp(subject());
    await scrollTo(tester, find.text('Tak zobaczy to klient'));

    const shown =
        'Dzien dobry Jan, przeglad kominiarski - 14.10.2026. Zapraszam. Kominiarstwo Testowe';
    expect(find.text(shown), findsOneWidget);
    // Over 70 characters, so one SMS only because the count is of the plain text.
    expect(shown.length, 83);
    expect(find.text('83 znaki · 1 SMS'), findsOneWidget);
  });

  testWidgets('S233: warns about a too long template and never blocks save', (tester) async {
    final states = StreamController<SettingsState>.broadcast();
    addTearDown(states.close);
    whenListen(cubit, states.stream, initialState: loaded.copyWith(template: 'a' * 460));

    await tester.pumpApp(subject());
    final l10n = tester.element(find.byType(SettingsView)).l10n;
    final warning = find.text(l10n.smsTooLong(3));
    for (final length in [460, 459]) {
      states.add(loaded.copyWith(template: 'a' * length));
      await tester.pump();
      final count = find.text(l10n.settingsSmsCount(length, length == 460 ? 4 : 3));
      await tester.scrollUntilVisible(
        count,
        length == 460 ? 200 : -200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(count, findsOneWidget);
      expect(warning, length == 460 ? findsOneWidget : findsNothing);
      await scrollTo(tester, save);
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    }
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

  group('home', () {
    final field = find.widgetWithText(TextFormField, 'ul. Polna 3, Łańcut');
    final locate = find.widgetWithText(OutlinedButton, 'Ustaw');

    testWidgets('without a home says where the route starts; Ustaw waits for an address', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(loaded);

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);

      expect(find.text('Bez tego trasa zaczyna się od pierwszej wizyty.'), findsOneWidget);
      expect(find.text('Usuń'), findsNothing);
      expect(tester.widget<OutlinedButton>(locate).onPressed, isNull);
    });

    testWidgets('S450: the address takes its limit', (tester) async {
      when(() => cubit.state).thenReturn(loaded);

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);

      final limited = find.descendant(
        of: find.byType(SettingsHomeAddressField),
        matching: find.byType(LimitedField),
      );
      expect(tester.widget<LimitedField>(limited).limit, TextLimits.address);
    });

    testWidgets('the typed address goes to the cubit, and Ustaw locates it', (tester) async {
      when(() => cubit.state).thenReturn(loaded.copyWith(homeAddress: 'ul. Polna 3'));
      when(() => cubit.locateHome()).thenAnswer((_) async {});

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);
      await tester.enterText(find.widgetWithText(TextFormField, 'ul. Polna 3'), 'ul. Polna 5');
      // The field scrolls itself into view; let that finish before the tap.
      await tester.pumpAndSettle();
      await scrollTo(tester, locate);
      await tester.tap(locate);

      verify(() => cubit.update(homeAddress: 'ul. Polna 5')).called(1);
      verify(() => cubit.locateHome()).called(1);
    });

    testWidgets('a set home says so and Usuń clears it', (tester) async {
      when(() => cubit.state)
          .thenReturn(loaded.copyWith(home: const Optional((lat: 50.0, lng: 22.0))));

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);
      await tester.tap(find.text('Usuń'));

      expect(find.text('Trasa zaczyna się i kończy w ustawionym miejscu.'), findsOneWidget);
      verify(() => cubit.clearHome()).called(1);
    });

    testWidgets('a found address empties the field and the form keeps its place', (
      tester,
    ) async {
      final typed = loaded.copyWith(homeAddress: 'ul. Polna 3');
      whenListen(
        cubit,
        Stream.value(
          typed.copyWith(
            homeAddress: '',
            homeFieldVersion: 1,
            home: const Optional((lat: 50.0, lng: 22.0)),
          ),
        ),
        initialState: typed,
      );

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);
      final offset = tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
      await tester.pump();

      expect(find.widgetWithText(TextFormField, 'ul. Polna 3'), findsNothing);
      expect(find.text('Trasa zaczyna się i kończy w ustawionym miejscu.'), findsOneWidget);
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels,
        offset,
      );
    });

    testWidgets('an address typed but never set is named under the field', (tester) async {
      when(() => cubit.state).thenReturn(
        loaded.copyWith(
          homeAddress: 'ul. Polna 3',
          error: const Optional(ProfileValidationError.homePending),
        ),
      );

      await tester.pumpApp(subject());
      await scrollTo(tester, locate);

      expect(find.textContaining('Naciśnij „Ustaw”'), findsOneWidget);
    });

    testWidgets('an address not found is named under the field', (tester) async {
      when(() => cubit.state).thenReturn(
        loaded.copyWith(error: const Optional(ProfileValidationError.homeNotFound)),
      );

      await tester.pumpApp(subject());
      await scrollTo(tester, field);

      expect(find.textContaining('Nie znaleźliśmy tego adresu.'), findsOneWidget);
    });

    testWidgets('a lookup in progress spins in Ustaw, is read aloud and holds Usuń', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(
        loaded.copyWith(
          homeAddress: 'ul. Polna 3',
          isLocatingHome: true,
          home: const Optional((lat: 50.0, lng: 22.0)),
        ),
      );

      await tester.pumpApp(subject());
      await scrollTo(tester, find.bySemanticsLabel('Sprawdzam adres'));

      expect(
        tester.getSemantics(find.bySemanticsLabel('Sprawdzam adres')),
        isSemantics(label: 'Sprawdzam adres', isLiveRegion: true),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Ustaw'), findsNothing);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Usuń')).onPressed, isNull);
    });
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

  testWidgets('a save ending while the page closes leaves the one under it', (tester) async {
    when(() => cubit.state).thenReturn(loaded);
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
    unawaited(router.push('/page'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(SettingsView), findsOneWidget);
    signals.add(SettingsSignal.saved);
    await tester.pumpAndSettle();

    expect(find.byType(SettingsView), findsNothing);
    expect(find.text('under'), findsOneWidget);
    expect(find.text(tester.element(find.text('under')).l10n.clientSaved), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (isOffline, toast) in [
    (false, 'Zapisano.'),
    (true, 'Zapisano. Wyślemy, gdy wróci zasięg.'),
  ]) {
    testWidgets('a saved signal confirms and closes the screen (offline: $isOffline)', (
      tester,
    ) async {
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
        App(
          router: router,
          connection: connectionCubit(
            AppConnectionState(
              banner: isOffline ? ConnectionBanner.offline : ConnectionBanner.none,
            ),
          ),
        ),
      );
      unawaited(router.push('/settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsView), findsOneWidget);

      signals.add(SettingsSignal.saved);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsView), findsNothing);
      expect(find.text(toast), findsOneWidget);
    });
  }
}
