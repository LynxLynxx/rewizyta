import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/restore/restore_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

import '../../helpers/emit_states.dart';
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

  /// The heading is its own node; the reason (or the count) is announced
  /// from the live region around it. `isSemantics` cannot match a heading
  /// level, the one thing Android reads.
  void expectAnnounced(WidgetTester tester, {required String title, required String lead}) {
    final heading = tester.getSemantics(find.text(title));
    expect(heading, isSemantics(isHeader: true, isLiveRegion: false, label: title));
    expect(heading.getSemanticsData().headingLevel, 1);
    expect(
      tester.getSemantics(find.textContaining(lead)),
      isSemantics(isHeader: false, isLiveRegion: true),
    );
  }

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
    expectAnnounced(tester, title: 'Pobieramy Twoje dane', lead: 'Możesz w tym czasie');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    await tester.tap(find.text('Wyloguj'));
    verify(cubit.signOut).called(1);
  });

  testWidgets('offline: says so in Polish and retries on request', (tester) async {
    await pumpView(tester, const RestoreFailed(SyncFailure.offline));

    expect(find.text('Dane jeszcze nie wróciły'), findsOneWidget);
    expect(find.textContaining('Brak internetu'), findsOneWidget);
    expectAnnounced(tester, title: 'Dane jeszcze nie wróciły', lead: 'Brak internetu');
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Spróbuj ponownie'));
    verify(cubit.retry).called(1);
  });

  testWidgets('a pull that fails replaces the progress with the reason and the retry', (
    tester,
  ) async {
    final states = emitStates<RestoreState>(cubit, const RestoreRunning());
    await tester.pumpApp(
      BlocProvider<RestoreCubit>.value(value: cubit, child: const RestoreView()),
    );

    states.add(const RestoreFailed(SyncFailure.offline));
    await tester.pump();

    expect(find.text('Dane jeszcze nie wróciły'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Spróbuj ponownie'), findsOneWidget);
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

  testWidgets('both buttons are reachable on a small phone at font scale 2', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpView(tester, const RestoreOtherAccount(22));
    expect(tester.takeException(), isNull);

    for (final button in ['Usuń i kontynuuj', 'Wyloguj']) {
      await tester.ensureVisible(find.text(button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(button));
    }

    verify(cubit.wipeOtherAccount).called(1);
    verify(cubit.signOut).called(1);
  });

  for (final (count, text) in [
    (1, 'Jeśli tamto konto jest usunięte, tej zmiany nie da się już zapisać.'),
    (3, 'Jeśli tamto konto jest usunięte, tych zmian nie da się już zapisać.'),
    (5, 'Jeśli tamto konto jest usunięte, tych zmian nie da się już zapisać.'),
  ]) {
    testWidgets('$count unsent: says what a deleted account means', (tester) async {
      await pumpView(tester, RestoreOtherAccount(count));

      expect(find.textContaining(text), findsOneWidget);
    });
  }

  for (final (count, text) in [
    (1, '1 zmiana z tamtego konta nie trafiła'),
    (5, '5 zmian z tamtego konta nie trafiło'),
    (12, '12 zmian z tamtego konta nie trafiło'),
    (22, '22 zmiany z tamtego konta nie trafiły'),
  ]) {
    testWidgets('$count unsent changes read in Polish', (tester) async {
      await pumpView(tester, RestoreOtherAccount(count));

      expect(find.textContaining(text), findsOneWidget);
    });
  }

  testWidgets('coming back to the app asks for a retry', (tester) async {
    await pumpView(tester, const RestoreFailed(SyncFailure.offline));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    verify(cubit.retry).called(1);
  });
}
