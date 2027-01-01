import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/account/delete_account_sheet.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/pump_app.dart';

class MockDeleteAccountCubit() extends MockCubit<DeleteAccountState> implements DeleteAccountCubit;

typedef Outcome = ({bool isDeleted, LocalizedException? error});

void main() {
  const filled = DeleteAccountState(password: 'password-123', word: 'usun', expectedWord: 'USUŃ');
  const deleting = DeleteAccountState(
    status: DeleteAccountStatus.deleting,
    password: 'password-123',
    word: 'usun',
    expectedWord: 'USUŃ',
  );
  const Outcome deleted = (isDeleted: true, error: null);
  const Outcome unconfirmed = (isDeleted: false, error: LocalizedDeletionUnconfirmedException());
  const question = 'Usunąć konto?';
  const submit = 'Usuń konto i dane';
  const unconfirmedText = LocalizedDeletionUnconfirmedException();

  late MockDeleteAccountCubit cubit;
  late Completer<Outcome> outcome;
  bool? result;
  late bool isClosed;

  setUp(() {
    cubit = MockDeleteAccountCubit();
    result = null;
    isClosed = false;
    // Made by the call: a completer from outside the test's zone is never pumped.
    when(cubit.submit).thenAnswer((_) => (outcome = Completer<Outcome>()).future);
    when(() => cubit.state).thenReturn(filled);
  });

  /// A screen with a button that opens the sheet, and the sheet open.
  Future<void> open(WidgetTester tester, {ConnectionCubit? connection}) async {
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showAppSheet<bool>(
                context,
                builder: (context) => BlocProvider<DeleteAccountCubit>.value(
                  value: cubit,
                  child: const DeleteAccountSheetView(),
                ),
              );
              isClosed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
      connection: connection,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  VoidCallback? submitAction(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

  TextButton textButton(WidgetTester tester, String text) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, text));

  Finder fields() => find.byType(TextField);

  Finder snackBar(String text) => find.widgetWithText(SnackBar, text);

  Future<String> unconfirmedMessage(WidgetTester tester) async =>
      unconfirmedText.message(tester.element(find.byType(Scaffold).first));

  /// Swipes the sheet down, and leaves it sliding out.
  Future<void> swipe(WidgetTester tester) async {
    await tester.fling(find.text(question), const Offset(0, 600), 2000);
    await tester.pump();
  }

  testWidgets('from top to bottom, and the word to type is given to the cubit', (tester) async {
    await open(tester);

    final tops = [
      find.text(question),
      find.textContaining('Usuniemy konto'),
      find.textContaining('Najpierw zapisz swoje dane.'),
      find.widgetWithText(TextButton, 'Eksportuj dane'),
      find.text('Hasło'),
      find.text('Wpisz słowo USUŃ'),
      find.text(submit),
      find.text('Anuluj'),
    ].map((finder) => tester.getTopLeft(finder).dy).toList();

    expect(tops, [...tops]..sort());
    verify(() => cubit.init(word: 'USUŃ')).called(greaterThan(0));
  });

  testWidgets('the fields update the cubit; the keyboard does not submit', (tester) async {
    await open(tester);

    await tester.enterText(fields().first, 'secret');
    await tester.enterText(fields().last, 'typed');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    verify(() => cubit.update(password: 'secret')).called(1);
    verify(() => cubit.update(word: 'typed')).called(1);
    verifyNever(cubit.submit);
  });

  testWidgets('submit is off while the cubit may not run', (tester) async {
    when(() => cubit.state).thenReturn(const DeleteAccountState(expectedWord: 'USUŃ'));

    await open(tester);

    expect(submitAction(tester), isNull);
  });

  testWidgets('S327: offline submit and export are off and say why; online they work again', (
    tester,
  ) async {
    final connection = connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline));
    final states = emitStates(
      connection,
      const AppConnectionState(banner: ConnectionBanner.offline),
    );

    await open(tester, connection: connection);

    expect(submitAction(tester), isNull);
    expect(textButton(tester, 'Eksportuj dane').onPressed, isNull);
    expect(find.text('Wymaga internetu.'), findsNWidgets(2));

    states.add(const AppConnectionState());
    await tester.pumpAndSettle();

    expect(find.text('Wymaga internetu.'), findsNothing);
    expect(textButton(tester, 'Eksportuj dane').onPressed, isNotNull);
    await tester.tap(find.text(submit));
    verify(cubit.submit).called(1);
  });

  testWidgets('S328: cancel closes the sheet with nothing', (tester) async {
    await open(tester);

    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(isClosed, isTrue);
    expect(result, isNull);
    verifyNever(cubit.submit);
  });

  for (final button in ['Anuluj', 'Eksportuj dane']) {
    testWidgets('a second tap on $button while the sheet closes pops nothing else', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.text(button));
      await tester.tap(find.text(button), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.byType(DeleteAccountSheetView), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });
  }

  testWidgets('S328: the export button closes the sheet asking for an export', (tester) async {
    await open(tester);

    await tester.tap(find.text('Eksportuj dane'));
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('while deleting: progress read aloud, everything off, back and a tap outside '
      'do nothing', (tester) async {
    final handle = tester.ensureSemantics();
    final states = emitStates(cubit, filled);
    await open(tester);

    states.add(deleting);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Łączymy się z serwerem'), findsOneWidget);
    expect(submitAction(tester), isNull);
    expect(textButton(tester, 'Eksportuj dane').onPressed, isNull);
    expect(textButton(tester, 'Anuluj').onPressed, isNull);
    expect(tester.widgetList<TextField>(fields()).map((field) => field.enabled), [false, false]);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(DeleteAccountSheetView), findsOneWidget);
    expect(isClosed, isFalse);
    handle.dispose();
  });

  testWidgets('back closes the sheet while nothing runs', (tester) async {
    await open(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
  });

  testWidgets('deleted: a toast, and the sheet does not pop itself', (tester) async {
    await open(tester);

    await tester.tap(find.text(submit));
    outcome.complete(deleted);
    await tester.pumpAndSettle();

    expect(snackBar('Usunięto konto.'), findsOneWidget);
    expect(find.byType(DeleteAccountSheetView), findsOneWidget);
    expect(isClosed, isFalse);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a call that may not run shows nothing', (tester) async {
    await open(tester);

    await tester.tap(find.text(submit));
    outcome.complete((isDeleted: false, error: null));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('S359: a wrong password stands under its field only', (tester) async {
    const wrong = LocalizedAuthFailedException(AuthFailure.invalidCredentials);
    when(() => cubit.state).thenReturn(filled.copyWith(failure: const Optional(wrong)));

    await open(tester);

    expect(find.text('Błędne hasło.'), findsOneWidget);
    expect(
      tester.widget<TextField>(fields().first).decoration!.errorText,
      'Błędne hasło.',
    );
    expect(
      find.text(wrong.message(tester.element(find.byType(DeleteAccountSheetView)))),
      findsNothing,
    );
  });

  for (final failure in <LocalizedException>[
    const LocalizedDeletionUnconfirmedException(),
    const LocalizedAccountFailedException(AccountFailure.server),
    const LocalizedAccountFailedException(AccountFailure.unauthorized),
    const LocalizedAuthFailedException(AuthFailure.offline),
    const LocalizedAuthFailedException(AuthFailure.rateLimited),
  ]) {
    testWidgets('S359: $failure stands above the buttons, read aloud, not in a toast', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final states = emitStates(cubit, filled);
      await open(tester);

      await tester.tap(find.text(submit));
      states.add(filled.copyWith(failure: Optional(failure)));
      outcome.complete((isDeleted: false, error: failure));
      await tester.pumpAndSettle();

      final text = find.text(failure.message(tester.element(find.byType(DeleteAccountSheetView))));
      expect(text, findsOneWidget);
      expect(tester.getSemantics(text), isSemantics(isLiveRegion: true));
      expect(tester.getTopLeft(text).dy, lessThan(tester.getTopLeft(find.text(submit)).dy));
      expect(tester.widget<TextField>(fields().first).decoration!.errorText, isNull);
      expect(find.byType(SnackBar), findsNothing);
      // The typed text stays and can be sent again.
      expect(submitAction(tester), isNotNull);
      handle.dispose();
    });
  }

  for (final (name, landing) in [
    ('while it slides out', const Duration(milliseconds: 20)),
    ('after it is gone', const Duration(seconds: 2)),
  ]) {
    testWidgets('S329: a failure $name after a swipe is a toast', (tester) async {
      final states = emitStates(cubit, filled);
      await open(tester);
      await tester.tap(find.text(submit));
      states.add(deleting);
      await tester.pump();

      await swipe(tester);
      await tester.pump(landing);
      final message = await unconfirmedMessage(tester);
      // The first landing finds the sheet still mounted.
      expect(
        find.byType(DeleteAccountSheetView),
        landing < const Duration(seconds: 1) ? findsOneWidget : findsNothing,
      );
      outcome.complete(unconfirmed);
      await tester.pumpAndSettle();

      expect(find.byType(DeleteAccountSheetView), findsNothing);
      expect(snackBar(message), findsOneWidget);
    });
  }

  testWidgets('S329: a failure after a swipe and a reopening stays until it can be read', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text(submit));
    final first = outcome;
    await swipe(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    first.complete(unconfirmed);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(snackBar(await unconfirmedMessage(tester)), findsOneWidget);
  });

  testWidgets('S329: a failure while the sheet is dragged down is a toast once it closes', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text(submit));

    final drag = await tester.startGesture(tester.getCenter(find.text(question)));
    await drag.moveBy(const Offset(0, 50));
    await drag.moveBy(const Offset(0, 50));
    await tester.pump();
    expect(find.byType(DeleteAccountSheetView), findsOneWidget);
    outcome.complete(unconfirmed);
    await tester.pump();
    await drag.moveBy(const Offset(0, 500));
    await drag.up();
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(snackBar(await unconfirmedMessage(tester)), findsOneWidget);
  });

  testWidgets('S329: of two swiped attempts the later outcome is the one shown', (tester) async {
    await open(tester);
    await tester.tap(find.text(submit));
    final first = outcome;
    await swipe(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(submit));
    await swipe(tester);
    await tester.pumpAndSettle();

    first.complete(unconfirmed);
    await tester.pumpAndSettle();
    outcome.complete(
      (
        isDeleted: false,
        error: const LocalizedAuthFailedException(AuthFailure.invalidCredentials),
      ),
    );
    await tester.pumpAndSettle();

    expect(snackBar('Błędne hasło.'), findsOneWidget);
    expect(snackBar(await unconfirmedMessage(tester)), findsNothing);
  });

  testWidgets('S329: the failure toast leaves after 25 s and lets the next one in', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text(submit));
    await swipe(tester);
    await tester.pumpAndSettle();
    outcome.complete(unconfirmed);
    await tester.pumpAndSettle();
    final message = await unconfirmedMessage(tester);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(const SnackBar(content: Text('other')));

    await tester.pump(const Duration(seconds: 24));
    await tester.pumpAndSettle();
    expect(snackBar(message), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(snackBar(message), findsNothing);
    expect(snackBar('other'), findsOneWidget);
  });

  testWidgets('S329: a retry takes the earlier failure toast down', (tester) async {
    await open(tester);
    await tester.tap(find.text(submit));

    final drag = await tester.startGesture(tester.getCenter(find.text(question)));
    await drag.moveBy(const Offset(0, 50));
    await drag.moveBy(const Offset(0, 50));
    await tester.pump();
    outcome.complete(unconfirmed);
    await tester.pump();
    await drag.moveBy(const Offset(0, -100));
    await drag.up();
    await tester.pumpAndSettle();
    final message = await unconfirmedMessage(tester);
    expect(find.byType(DeleteAccountSheetView), findsOneWidget);
    expect(snackBar(message), findsOneWidget);

    await tester.tap(find.text(submit));
    await tester.pumpAndSettle();

    expect(snackBar(message), findsNothing);
  });

  testWidgets('a second tap that may not run leaves the toasts alone', (tester) async {
    await open(tester);
    final tap = submitAction(tester)!;
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(const SnackBar(content: Text('other')));
    await tester.pumpAndSettle();
    when(() => cubit.state).thenReturn(deleting);

    tap();
    await tester.pumpAndSettle();

    expect(snackBar('other'), findsOneWidget);
  });

  testWidgets('S329: a wrong password after a swipe is a toast', (tester) async {
    await open(tester);
    await tester.tap(find.text(submit));

    await swipe(tester);
    await tester.pumpAndSettle();
    outcome.complete(
      (
        isDeleted: false,
        error: const LocalizedAuthFailedException(AuthFailure.invalidCredentials),
      ),
    );
    await tester.pumpAndSettle();

    expect(snackBar('Błędne hasło.'), findsOneWidget);
  });

  testWidgets('S329: success after a swipe is a toast', (tester) async {
    final states = emitStates(cubit, filled);
    await open(tester);
    await tester.tap(find.text(submit));
    states.add(deleting);
    await tester.pump();

    await swipe(tester);
    await tester.pumpAndSettle();
    outcome.complete(deleted);
    await tester.pumpAndSettle();

    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(snackBar('Usunięto konto.'), findsOneWidget);
  });

  testWidgets('a swiped sheet and a reopened one both deleted: one toast', (tester) async {
    await open(tester);
    await tester.tap(find.text(submit));
    final first = outcome;
    await swipe(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(submit));

    first.complete(deleted);
    outcome.complete(deleted);
    await tester.pumpAndSettle();
    expect(snackBar('Usunięto konto.'), findsOneWidget);

    // Nothing waits behind it.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets("the router's gate removes the sheet once the account is gone", (tester) async {
    final gate = ValueNotifier(SessionGate.ready);
    addTearDown(gate.dispose);
    final router = GoRouter(
      initialLocation: '/more/account',
      refreshListenable: gate,
      redirect: (context, state) =>
          sessionRedirect(gate: gate.value, location: state.matchedLocation),
      routes: [
        GoRoute(
          path: '/sign-in',
          builder: (context, state) => const Scaffold(body: Text('sign in')),
        ),
        ShellRoute(
          builder: (context, state, child) => Scaffold(body: child),
          routes: [
            GoRoute(
              path: '/more/account',
              builder: (context, state) => TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  builder: (context) => BlocProvider<DeleteAccountCubit>.value(
                    value: cubit,
                    child: const DeleteAccountSheetView(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<ConnectionCubit>.value(
        value: connectionCubit(),
        child: MaterialApp.router(
          theme: AppTheme.light(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(submit));

    gate.value = SessionGate.signedOut;
    await tester.pumpAndSettle();
    expect(find.byType(DeleteAccountSheetView), findsNothing);
    expect(find.text('sign in'), findsOneWidget);
    outcome.complete(deleted);
    await tester.pumpAndSettle();

    expect(snackBar('Usunięto konto.'), findsOneWidget);
  });
}
