import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/sign_in/sign_in_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

import '../../helpers/emit_states.dart';
import '../../helpers/expect_field_wiring.dart';
import '../../helpers/pump_app.dart';

class MockSignInCubit() extends MockCubit<SignInState> implements SignInCubit;

void main() {
  const email = 'jan@example.com';
  late MockSignInCubit cubit;
  late StreamController<Object> errors;
  late StreamController<SignInSignal> signals;

  setUp(() {
    cubit = MockSignInCubit();
    errors = StreamController<Object>.broadcast();
    signals = StreamController<SignInSignal>.broadcast();
    when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
    when(() => cubit.signalStream).thenAnswer((_) => signals.stream);
    when(cubit.submit).thenAnswer((_) async {});
    when(cubit.resendCode).thenAnswer((_) async {});
  });

  tearDown(() async {
    await errors.close();
    await signals.close();
  });

  Future<void> pumpView(WidgetTester tester, SignInState state) async {
    when(() => cubit.state).thenReturn(state);
    await tester.pumpApp(BlocProvider<SignInCubit>.value(value: cubit, child: const SignInView()));
  }

  FilledButton submitButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton));

  group('sign in', () {
    testWidgets('asks for the e-mail and the password', (tester) async {
      await pumpView(tester, const SignInState());

      expect(find.text('Zaloguj się'), findsNWidgets(2));
      expect(find.text('E-mail'), findsOneWidget);
      expect(find.text('Hasło'), findsOneWidget);
      expect(find.text('Załóż konto'), findsOneWidget);
      expect(find.text('Nie pamiętasz hasła?'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('each field shows its value and updates the cubit; a complete form submits', (
      tester,
    ) async {
      await pumpView(tester, const SignInState(email: email, password: 'abc'));

      await expectFieldWiring(tester, {
        email: (value) => cubit.update(email: value),
        'abc': (value) => cubit.update(password: value),
      });
      await tester.tap(find.byType(FilledButton));

      verify(cubit.submit).called(1);
    });

    testWidgets('a filled form enables the submit button', (tester) async {
      final states = emitStates(cubit, const SignInState());
      await tester.pumpApp(
        BlocProvider<SignInCubit>.value(value: cubit, child: const SignInView()),
      );

      states.add(const SignInState(email: email, password: 'abc'));
      await tester.pump();

      expect(submitButton(tester).onPressed, isNotNull);
    });

    testWidgets('the title is a level-1 heading, announced when the step changes', (
      tester,
    ) async {
      await pumpView(tester, const SignInState());

      // The title comes before the button that carries the same words.
      final title = tester.getSemantics(find.text('Zaloguj się').first);
      expect(title, isSemantics(isHeader: true, isLiveRegion: true, label: 'Zaloguj się'));
      // `isSemantics` cannot match a heading level, the one thing Android reads.
      expect(title.getSemanticsData().headingLevel, 1);
    });

    testWidgets('the links open account creation and the reset', (tester) async {
      await pumpView(tester, const SignInState());

      await tester.tap(find.text('Załóż konto'));
      await tester.tap(find.text('Nie pamiętasz hasła?'));

      verify(() => cubit.goTo(SignInStep.signUp)).called(1);
      verify(() => cubit.goTo(SignInStep.requestReset)).called(1);
    });

    testWidgets('shows an error as a snackbar', (tester) async {
      await pumpView(tester, const SignInState());

      errors.add(const LocalizedAuthFailedException(AuthFailure.offline));
      // One frame delivers the error, the next shows the snackbar.
      await tester.pump();
      await tester.pump();

      expect(find.text('Wymaga internetu.'), findsOneWidget);
    });
  });

  testWidgets('account creation names the password minimum and keeps the e-mail', (tester) async {
    whenListen(
      cubit,
      Stream.value(const SignInState(step: SignInStep.signUp, email: email)),
      initialState: const SignInState(email: email),
    );
    await tester.pumpApp(BlocProvider<SignInCubit>.value(value: cubit, child: const SignInView()));
    await tester.pump();

    expect(find.text('Co najmniej $minPasswordLength znaków'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, email), findsOneWidget);
    expect(find.text('Wróć do logowania'), findsOneWidget);
  });

  group('codes', () {
    testWidgets('the confirm step names the address and resends the code', (tester) async {
      await pumpView(tester, const SignInState(step: SignInStep.confirmSignUp, email: email));

      expect(find.text('Potwierdź e-mail'), findsOneWidget);
      expect(find.textContaining(email), findsOneWidget);
      expect(find.text('Kod z e-maila'), findsOneWidget);
      expect(find.text('Hasło'), findsNothing);

      await tester.tap(find.text('Wyślij kod ponownie'));
      verify(cubit.resendCode).called(1);

      signals.add(SignInSignal.codeSent);
      await tester.pump();
      expect(find.text('Wysłaliśmy nowy kod.'), findsOneWidget);
    });

    testWidgets('asking for a reset code takes only the e-mail', (tester) async {
      await pumpView(tester, const SignInState(step: SignInStep.requestReset, email: email));

      expect(find.text('Nowe hasło'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Wyślij kod'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNotNull);
    });

    testWidgets('the reset step takes the code and the new password', (tester) async {
      await pumpView(tester, const SignInState(step: SignInStep.resetPassword, email: email));

      expect(find.text('Kod z e-maila'), findsOneWidget);
      expect(find.text('Nowe hasło'), findsNWidgets(2));
      expect(find.text('Ustaw hasło'), findsOneWidget);
      expect(find.textContaining(email), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('the reset step shows the code and the password and updates the cubit', (
      tester,
    ) async {
      await pumpView(
        tester,
        const SignInState(
          step: SignInStep.resetPassword,
          email: email,
          code: '123456',
          password: 'abc',
        ),
      );

      await expectFieldWiring(tester, {
        '123456': (value) => cubit.update(code: value),
        'abc': (value) => cubit.update(password: value),
      });
    });

    testWidgets("the reset step's keyboard action submits", (tester) async {
      await pumpView(tester, const SignInState(step: SignInStep.resetPassword, email: email));

      await tester.showKeyboard(find.byType(TextFormField).last);
      await tester.testTextInput.receiveAction(TextInputAction.done);

      verify(cubit.submit).called(1);
    });
  });

  group('field errors', () {
    testWidgets('an e-mail in the wrong shape is named on its field', (tester) async {
      await pumpView(tester, const SignInState(email: 'jan@', password: 'abc'));

      expect(find.text('Wpisz e-mail jak jan@example.pl.'), findsOneWidget);
      // A screen reader reads it with the field it belongs to.
      final field = tester.getSemantics(find.byType(TextFormField).first).getSemanticsData();
      expect(
        field.label,
        allOf(startsWith('E-mail'), contains('Wpisz e-mail jak jan@example.pl.')),
      );
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('a code with the wrong digit count is named on its field', (tester) async {
      await pumpView(
        tester,
        const SignInState(step: SignInStep.confirmSignUp, email: email, code: '123'),
      );

      expect(find.text('Wpisz 6-cyfrowy kod.'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
    });

    testWidgets('empty fields show no error', (tester) async {
      await pumpView(tester, const SignInState());

      expect(find.textContaining('Wpisz'), findsNothing);
    });

    testWidgets('a right code shows no error', (tester) async {
      await pumpView(
        tester,
        const SignInState(step: SignInStep.resetPassword, email: email, code: '123 456'),
      );

      expect(find.text('Kod z e-maila'), findsOneWidget);
      expect(find.text('Wpisz 6-cyfrowy kod.'), findsNothing);
    });
  });

  testWidgets('while a call runs, every button waits', (tester) async {
    await pumpView(
      tester,
      const SignInState(step: SignInStep.confirmSignUp, email: email, code: '123456', isBusy: true),
    );

    final buttons = [
      ...tester.widgetList<ButtonStyleButton>(
        find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    ];
    expect(buttons, hasLength(3));
    expect(buttons.map((b) => b.onPressed), everyElement(isNull));
  });

  testWidgets('while a call runs, the submit button shows and announces it', (tester) async {
    await pumpView(tester, const SignInState(email: email, password: 'abc', isBusy: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(CircularProgressIndicator)),
      isSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        isLiveRegion: true,
        label: 'Łączymy się z serwerem',
      ),
    );
  });

  testWidgets('an idle form shows no progress', (tester) async {
    await pumpView(tester, const SignInState(email: email, password: 'abc'));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Zaloguj się'), findsOneWidget);
  });

  testWidgets("the code step's keyboard action submits", (tester) async {
    await pumpView(
      tester,
      const SignInState(step: SignInStep.confirmSignUp, email: email, code: '123456'),
    );

    await tester.showKeyboard(find.byType(TextFormField));
    await tester.testTextInput.receiveAction(TextInputAction.done);

    verify(cubit.submit).called(1);
  });

  testWidgets("the password field's keyboard action submits", (tester) async {
    await pumpView(tester, const SignInState(email: email, password: 'abc'));

    await tester.showKeyboard(find.byType(TextFormField).last);
    await tester.testTextInput.receiveAction(TextInputAction.done);

    verify(cubit.submit).called(1);
  });

  testWidgets('system back waits while a call runs', (tester) async {
    await pumpView(
      tester,
      const SignInState(step: SignInStep.confirmSignUp, email: email, isBusy: true),
    );

    await tester.binding.handlePopRoute();
    await tester.pump();

    verifyNever(() => cubit.goTo(SignInStep.signIn));
  });

  testWidgets('system back returns to sign in from another step', (tester) async {
    await pumpView(tester, const SignInState(step: SignInStep.confirmSignUp, email: email));

    await tester.binding.handlePopRoute();
    await tester.pump();

    verify(() => cubit.goTo(SignInStep.signIn)).called(1);
  });

  testWidgets('system back follows the step the form moved to', (tester) async {
    final states = emitStates(cubit, const SignInState());
    await tester.pumpApp(BlocProvider<SignInCubit>.value(value: cubit, child: const SignInView()));

    states.add(const SignInState(step: SignInStep.signUp));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();

    verify(() => cubit.goTo(SignInStep.signIn)).called(1);
  });
}
