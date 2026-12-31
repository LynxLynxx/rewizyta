import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta/pages/account/widgets/analytics_switch.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/pump_app.dart';

class MockAccountCubit() extends MockCubit<AccountState> implements AccountCubit;

void main() {
  late MockAccountCubit cubit;

  setUp(() {
    cubit = MockAccountCubit();
    when(() => cubit.signOut()).thenAnswer((_) async {});
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(
      () => cubit.setAnalyticsGranted(granted: any(named: 'granted')),
    ).thenAnswer((_) async {});
  });

  Widget subject() => BlocProvider<AccountCubit>.value(value: cubit, child: const AccountView());

  testWidgets('says what signing out keeps', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(find.text('Konto'), findsOneWidget);
    expect(find.textContaining('Klienci, terminy i historia zostają na koncie'), findsOneWidget);
  });

  testWidgets('signs out at once when nothing is unsent', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pump();

    verify(() => cubit.signOut()).called(1);
    expect(find.text('Wylogować się?'), findsNothing);
  });

  testWidgets('asks first when changes are unsent, and counts them', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 3));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();

    expect(find.text('Wylogować się?'), findsOneWidget);
    expect(find.textContaining('3 zmiany czekają na wysłanie.'), findsOneWidget);
    verifyNever(() => cubit.signOut());
  });

  testWidgets('Anuluj keeps the user signed in', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 1));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    verifyNever(() => cubit.signOut());
    expect(find.text('Wylogować się?'), findsNothing);
  });

  testWidgets('Wyloguj mimo to signs out', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 1));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj mimo to'));
    await tester.pumpAndSettle();

    verify(() => cubit.signOut()).called(1);
  });

  for (final (consent, on) in [
    (AnalyticsConsent.granted, true),
    (AnalyticsConsent.refused, false),
    (AnalyticsConsent.undecided, false),
  ]) {
    testWidgets('S195: with $consent the switch is ${on ? 'on' : 'off'}; a tap calls the cubit', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(AccountState(consent: consent));

      await tester.pumpApp(subject());

      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, on);
      expect(find.text('Statystyki użycia'), findsOneWidget);
      expect(
        find.text(
          'Pomagają nam ulepszać aplikację. Bez danych Twoich klientów. '
          'Możesz to zmienić w każdej chwili.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(find.byType(SwitchListTile)).dy,
        lessThan(tester.getTopLeft(find.byType(OutlinedButton)).dy),
      );

      await tester.tap(find.byType(Switch));
      await tester.pump();

      verify(() => cubit.setAnalyticsGranted(granted: !on)).called(1);
      // The switch follows the state, not the tap.
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, on);
    });
  }

  testWidgets('S195: unavailable leaves no switch, no hint and no gap', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Statystyki użycia'), findsNothing);
    expect(find.textContaining('Pomagają nam'), findsNothing);
    expect(tester.getSize(find.byType(AnalyticsSwitch)).height, 0);
    expect(find.text('Wyloguj się'), findsOneWidget);
  });

  testWidgets('S196: a failed write shows a snackbar and the switch stays', (tester) async {
    final errors = StreamController<Object>.broadcast();
    addTearDown(errors.close);
    when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
    when(
      () => cubit.state,
    ).thenReturn(const AccountState(consent: AnalyticsConsent.granted));
    when(() => cubit.setAnalyticsGranted(granted: false)).thenAnswer((_) async {
      // What a failed database write turns into.
      errors.add(LocalizedException.create(Exception('disk')));
    });

    await tester.pumpApp(subject());
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(SnackBar, 'Coś poszło nie tak'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
  });
}
