import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

import '../../helpers/pump_app.dart';

class MockAccountCubit() extends MockCubit<AccountState> implements AccountCubit;

void main() {
  late MockAccountCubit cubit;

  setUp(() {
    cubit = MockAccountCubit();
    when(() => cubit.signOut()).thenAnswer((_) async {});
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
}
