import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/account/change_password_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/pump_app.dart';

class MockChangePasswordCubit()
    extends MockCubit<ChangePasswordState>
    implements ChangePasswordCubit;

typedef Outcome = ({bool isChanged, LocalizedException? error});

void main() {
  const filled = ChangePasswordState(
    currentPassword: 'password-123',
    newPassword: 'new-password-1',
  );
  const saving = ChangePasswordState(
    status: ChangePasswordStatus.saving,
    currentPassword: 'password-123',
    newPassword: 'new-password-1',
  );
  const Outcome changed = (isChanged: true, error: null);
  const wrong = LocalizedAuthFailedException(AuthFailure.invalidCredentials);
  const unconfirmed = LocalizedAuthFailedException(AuthFailure.passwordUnconfirmed);
  const title = 'Zmień hasło';
  const submit = 'Ustaw hasło';

  late MockChangePasswordCubit cubit;
  late Completer<Outcome> outcome;
  late bool isClosed;

  setUp(() {
    cubit = MockChangePasswordCubit();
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
              await showAppSheet<void>(
                context,
                builder: (context) => BlocProvider<ChangePasswordCubit>.value(
                  value: cubit,
                  child: const ChangePasswordSheetView(),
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

  Finder fields() => find.byType(TextField);

  Finder snackBar(String text) => find.widgetWithText(SnackBar, text);

  String message(WidgetTester tester, LocalizedException failure) =>
      failure.message(tester.element(find.byType(Scaffold).first));

  /// Swipes the sheet down, and leaves it sliding out.
  Future<void> swipe(WidgetTester tester) async {
    await tester.fling(find.text(title), const Offset(0, 600), 2000);
    await tester.pump();
  }

  testWidgets('from top to bottom; the new password field offers one to save', (tester) async {
    await open(tester);

    final tops = [
      find.text(title),
      find.text('Obecne hasło'),
      find.text('Nowe hasło'),
      find.text('Co najmniej 8 znaków'),
      find.text(submit),
      find.text('Anuluj'),
    ].map((finder) => tester.getTopLeft(finder).dy).toList();

    expect(tops, [...tops]..sort());
    expect(tester.widgetList<TextField>(fields()).map((field) => field.autofillHints), [
      [AutofillHints.password],
      [AutofillHints.newPassword],
    ]);
    // One group of their own, so the new password is saved with the current one.
    expect(fields().evaluate().map(AutofillGroup.maybeOf).toSet(), [isNotNull]);
  });

  testWidgets('the fields update the cubit; the keyboard does not submit', (tester) async {
    await open(tester);

    await tester.enterText(fields().first, 'secret');
    await tester.enterText(fields().last, 'typed');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    verify(() => cubit.update(currentPassword: 'secret')).called(1);
    verify(() => cubit.update(newPassword: 'typed')).called(1);
    verifyNever(cubit.submit);
  });

  testWidgets('submit is off while the cubit may not run', (tester) async {
    when(() => cubit.state).thenReturn(const ChangePasswordState());

    await open(tester);

    expect(submitAction(tester), isNull);
  });

  testWidgets('S366: offline submit is off and says why; online it works again', (tester) async {
    final connection = connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline));
    final states = emitStates(
      connection,
      const AppConnectionState(banner: ConnectionBanner.offline),
    );

    await open(tester, connection: connection);

    expect(submitAction(tester), isNull);
    expect(find.text('Wymaga internetu.'), findsOneWidget);

    states.add(const AppConnectionState());
    await tester.pumpAndSettle();

    expect(find.text('Wymaga internetu.'), findsNothing);
    await tester.tap(find.text(submit));
    verify(cubit.submit).called(1);
  });

  testWidgets('cancel closes the sheet and pops nothing else on a second tap', (tester) async {
    await open(tester);

    await tester.tap(find.text('Anuluj'));
    await tester.tap(find.text('Anuluj'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordSheetView), findsNothing);
    expect(find.text('open'), findsOneWidget);
    verifyNever(cubit.submit);
  });

  testWidgets('while saving: progress read aloud, everything off, back and a tap outside '
      'do nothing', (tester) async {
    final handle = tester.ensureSemantics();
    final states = emitStates(cubit, filled);
    await open(tester);

    states.add(saving);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Łączymy się z serwerem'), findsOneWidget);
    expect(submitAction(tester), isNull);
    expect(
      tester.widget<TextButton>(find.widgetWithText(TextButton, 'Anuluj')).onPressed,
      isNull,
    );
    expect(tester.widgetList<TextField>(fields()).map((field) => field.enabled), [false, false]);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ChangePasswordSheetView), findsOneWidget);
    expect(isClosed, isFalse);
    handle.dispose();
  });

  testWidgets('S366: success closes only the sheet and shows the snackbar', (tester) async {
    final states = emitStates(cubit, filled);
    await open(tester);

    await tester.tap(find.text(submit));
    // The sheet may not be popped by back now; its own pop still works.
    states.add(saving);
    await tester.pump();
    outcome.complete(changed);
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordSheetView), findsNothing);
    expect(isClosed, isTrue);
    expect(find.text('open'), findsOneWidget);
    expect(snackBar('Zmieniono hasło.'), findsOneWidget);
  });

  /// What the autofill context was finished with, in order: true offers to save.
  List<Object?> autofillSaves(WidgetTester tester) => [
    for (final call in tester.testTextInput.log)
      if (call.method == 'TextInput.finishAutofillContext') call.arguments,
  ];

  testWidgets('success offers the new password for saving', (tester) async {
    await open(tester);

    await tester.tap(find.text(submit));
    expect(autofillSaves(tester), isEmpty);
    outcome.complete(changed);
    await tester.pumpAndSettle();

    // The sheet's own disposal follows with a cancel.
    expect(autofillSaves(tester), [true, false]);
  });

  testWidgets('a failure then cancel offers nothing to save', (tester) async {
    await open(tester);

    await tester.tap(find.text(submit));
    outcome.complete((isChanged: false, error: unconfirmed));
    await tester.pumpAndSettle();
    expect(autofillSaves(tester), isEmpty);

    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    expect(autofillSaves(tester), [false]);
  });

  testWidgets('a call that may not run shows nothing and keeps the sheet', (tester) async {
    await open(tester);

    await tester.tap(find.text(submit));
    outcome.complete((isChanged: false, error: null));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(ChangePasswordSheetView), findsOneWidget);
  });

  testWidgets('S366: a wrong password stands under its field only', (tester) async {
    when(() => cubit.state).thenReturn(filled.copyWith(failure: const Optional(wrong)));

    await open(tester);

    expect(find.text('Błędne hasło.'), findsOneWidget);
    expect(tester.widget<TextField>(fields().first).decoration!.errorText, 'Błędne hasło.');
    expect(tester.widget<TextField>(fields().last).decoration!.errorText, isNull);
    expect(find.text(message(tester, wrong)), findsNothing);
  });

  for (final failure in <LocalizedException>[
    unconfirmed,
    const LocalizedAuthFailedException(AuthFailure.weakPassword),
    const LocalizedAuthFailedException(AuthFailure.offline),
    const LocalizedAuthFailedException(AuthFailure.rateLimited),
    const LocalizedAuthFailedException(AuthFailure.unknown),
  ]) {
    testWidgets('S366: $failure stands above the buttons, read aloud, not in a toast', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final states = emitStates(cubit, filled);
      await open(tester);

      await tester.tap(find.text(submit));
      states.add(filled.copyWith(failure: Optional(failure)));
      outcome.complete((isChanged: false, error: failure));
      await tester.pumpAndSettle();

      final text = find.text(message(tester, failure));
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
    for (final (name_, landed, text) in <(String, Outcome, String?)>[
      ('success', changed, 'Zmieniono hasło.'),
      ('a wrong password', (isChanged: false, error: wrong), 'Błędne hasło.'),
      ('a failure', (isChanged: false, error: unconfirmed), null),
    ]) {
      testWidgets('S366: $name_ $name after a swipe is a snackbar', (tester) async {
        final states = emitStates(cubit, filled);
        await open(tester);
        await tester.tap(find.text(submit));
        states.add(saving);
        await tester.pump();

        await swipe(tester);
        await tester.pump(landing);
        final expected = text ?? message(tester, unconfirmed);
        outcome.complete(landed);
        await tester.pumpAndSettle();

        expect(find.byType(ChangePasswordSheetView), findsNothing);
        expect(find.text('open'), findsOneWidget);
        expect(snackBar(expected), findsOneWidget);
      });
    }
  }

  testWidgets('S366: a failure while the sheet is dragged down is a snackbar once it closes', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text(submit));

    final drag = await tester.startGesture(tester.getCenter(find.text(title)));
    await drag.moveBy(const Offset(0, 50));
    await drag.moveBy(const Offset(0, 50));
    await tester.pump();
    expect(find.byType(ChangePasswordSheetView), findsOneWidget);
    outcome.complete((isChanged: false, error: unconfirmed));
    await tester.pump();
    await drag.moveBy(const Offset(0, 500));
    await drag.up();
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordSheetView), findsNothing);
    expect(snackBar(message(tester, unconfirmed)), findsOneWidget);
  });

  testWidgets('S366: the failure snackbar leaves after 25 s and lets the next one in', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text(submit));
    await swipe(tester);
    await tester.pumpAndSettle();
    outcome.complete((isChanged: false, error: unconfirmed));
    await tester.pumpAndSettle();
    final text = message(tester, unconfirmed);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(const SnackBar(content: Text('other')));

    await tester.pump(const Duration(seconds: 24));
    await tester.pumpAndSettle();
    expect(snackBar(text), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(snackBar(text), findsNothing);
    expect(snackBar('other'), findsOneWidget);
  });

  testWidgets('S366: a retry takes the earlier failure snackbar down', (tester) async {
    await open(tester);
    await tester.tap(find.text(submit));

    final drag = await tester.startGesture(tester.getCenter(find.text(title)));
    await drag.moveBy(const Offset(0, 50));
    await drag.moveBy(const Offset(0, 50));
    await tester.pump();
    outcome.complete((isChanged: false, error: unconfirmed));
    await tester.pump();
    await drag.moveBy(const Offset(0, -100));
    await drag.up();
    await tester.pumpAndSettle();
    final text = message(tester, unconfirmed);
    expect(find.byType(ChangePasswordSheetView), findsOneWidget);
    expect(snackBar(text), findsOneWidget);

    await tester.tap(find.text(submit));
    await tester.pumpAndSettle();

    expect(snackBar(text), findsNothing);
  });

  testWidgets('a second tap that may not run leaves the snackbars alone', (tester) async {
    await open(tester);
    final tap = submitAction(tester)!;
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .showSnackBar(const SnackBar(content: Text('other')));
    await tester.pumpAndSettle();
    when(() => cubit.state).thenReturn(saving);

    tap();
    await tester.pumpAndSettle();

    expect(snackBar('other'), findsOneWidget);
  });
}
