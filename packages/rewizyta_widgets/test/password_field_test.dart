import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import 'helpers/pump_app.dart';

void main() {
  TextField field(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField));

  testWidgets('a hidden field under its label, with value, helper and error', (tester) async {
    await tester.pumpApp(
      Scaffold(
        body: PasswordField(
          label: 'Label',
          initialValue: 'kept',
          helperText: 'Helper',
          onChanged: (_) {},
        ),
      ),
    );

    expect(find.text('Label'), findsOneWidget);
    expect(find.text('Helper'), findsOneWidget);
    expect(field(tester).controller!.text, 'kept');
    expect(field(tester).obscureText, isTrue);
    expect(field(tester).autocorrect, isFalse);
    expect(field(tester).enableSuggestions, isFalse);
    expect(field(tester).enabled, isTrue);
    expect(field(tester).textInputAction, TextInputAction.done);
    expect(field(tester).autofillHints, [AutofillHints.password]);
  });

  testWidgets('passes on typing and the keyboard action', (tester) async {
    final changes = <String>[];
    final submits = <String>[];
    await tester.pumpApp(
      Scaffold(
        body: PasswordField(label: 'Label', onChanged: changes.add, onSubmitted: submits.add),
      ),
    );

    await tester.enterText(find.byType(TextField), 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);

    expect(changes, ['secret']);
    expect(submits, ['secret']);
  });

  testWidgets('a new password, disabled, with an error', (tester) async {
    await tester.pumpApp(
      Scaffold(
        body: PasswordField(
          label: 'Label',
          onChanged: (_) {},
          errorText: 'Wrong',
          enabled: false,
          isNewPassword: true,
          textInputAction: TextInputAction.next,
        ),
      ),
    );

    expect(find.text('Wrong'), findsOneWidget);
    expect(field(tester).enabled, isFalse);
    expect(field(tester).textInputAction, TextInputAction.next);
    expect(field(tester).autofillHints, [AutofillHints.newPassword]);
  });
}
