import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/restore/restore_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

import '../../helpers/pump_app.dart';

class MockRestoreCubit() extends MockCubit<RestoreState> implements RestoreCubit;

void main() {
  late MockRestoreCubit cubit;

  setUp(() {
    cubit = MockRestoreCubit();
    when(cubit.retry).thenAnswer((_) async {});
    when(cubit.wipeOtherAccount).thenAnswer((_) async {});
    when(cubit.signOut).thenAnswer((_) async {});
  });

  Future<void> pumpView(WidgetTester tester, RestoreState state) async {
    when(() => cubit.state).thenReturn(state);
    await tester.pumpApp(
      BlocProvider<RestoreCubit>.value(value: cubit, child: const RestoreView()),
    );
  }

  testWidgets('while the pull runs: progress, no skip, sign-out offered', (tester) async {
    await pumpView(tester, const RestoreRunning());

    expect(find.text('Pobieramy Twoje dane'), findsOneWidget);
    expect(find.textContaining('Możesz w tym czasie wyjść z aplikacji'), findsOneWidget);
    expect(find.bySemanticsLabel('Pobieramy Twoje dane'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    await tester.tap(find.text('Wyloguj'));
    verify(cubit.signOut).called(1);
  });

  testWidgets('offline: says so in Polish and retries on request', (tester) async {
    await pumpView(tester, const RestoreFailed(SyncFailure.offline));

    expect(find.text('Dane jeszcze nie wróciły'), findsOneWidget);
    expect(find.textContaining('Brak internetu'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Spróbuj ponownie'));
    verify(cubit.retry).called(1);
  });

  testWidgets('a server failure names it and offers the retry', (tester) async {
    await pumpView(tester, const RestoreFailed(SyncFailure.server));

    expect(find.textContaining('Serwer nie odpowiada'), findsOneWidget);
    expect(find.text('Spróbuj ponownie'), findsOneWidget);
  });

  testWidgets("another account's unsent changes: the count, delete or sign out", (tester) async {
    await pumpView(tester, const RestoreOtherAccount(3));

    expect(find.text('Na telefonie są dane innego konta'), findsOneWidget);
    expect(find.textContaining('3 zmiany z tamtego konta nie trafiły na serwer'), findsOneWidget);

    await tester.tap(find.text('Usuń i kontynuuj'));
    verify(cubit.wipeOtherAccount).called(1);
    await tester.tap(find.text('Wyloguj'));
    verify(cubit.signOut).called(1);
  });

  testWidgets('five unsent changes read in the plural', (tester) async {
    await pumpView(tester, const RestoreOtherAccount(5));

    expect(find.textContaining('5 zmian z tamtego konta nie trafiło'), findsOneWidget);
  });

  testWidgets('coming back to the app asks for a retry', (tester) async {
    await pumpView(tester, const RestoreFailed(SyncFailure.offline));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    verify(cubit.retry).called(1);
  });
}
