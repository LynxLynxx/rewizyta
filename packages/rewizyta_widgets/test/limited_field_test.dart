import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import 'helpers/pump_app.dart';

void main() {
  late List<String> changes;

  setUp(() => changes = []);

  Future<void> pumpField(
    WidgetTester tester, {
    String initialValue = '',
    int limit = 20,
    double textScale = 1,
  }) => tester.pumpApp(
    Scaffold(
      body: LimitedField(
        label: 'Label',
        limit: limit,
        initialValue: initialValue,
        builder: (controller, formatters) => TextFormField(
          controller: controller,
          inputFormatters: formatters,
          onChanged: changes.add,
          maxLines: null,
        ),
      ),
    ),
    textScale: textScale,
  );

  TextEditingController controller(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  AppLocalizations l10n(WidgetTester tester) => tester.element(find.byType(LimitedField)).l10n;

  Future<void> edit(WidgetTester tester, String text, {int? cursor}) async {
    await tester.showKeyboard(find.byType(TextField));
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: cursor ?? text.length),
      ),
    );
    await tester.pump();
  }

  group('S452: a text already over the limit', () {
    final long = 'a' * 30;

    testWidgets('opens whole', (tester) async {
      await pumpField(tester, initialValue: long);

      expect(controller(tester).text, long);
      expect(changes, isEmpty);
    });

    testWidgets('loses only the character that is deleted', (tester) async {
      await pumpField(tester, initialValue: long);

      await edit(tester, long.substring(1), cursor: 0);

      expect(controller(tester).text.length, long.length - 1);
      expect(changes.single.length, long.length - 1);
    });

    const stored = 'abcdefghijklmnopqrstuvwxyz0123';

    testWidgets('comes back whole on undo', (tester) async {
      await pumpField(tester, initialValue: stored);
      await tester.showKeyboard(find.byType(TextField));
      await tester.pump(const Duration(milliseconds: 500));
      final shortened = stored.replaceRange(8, 23, '');
      await edit(tester, shortened, cursor: 8);
      await tester.pump(const Duration(milliseconds: 500));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(controller(tester).text, stored);
    });

    testWidgets('grows back to its stored length, and no further', (tester) async {
      await pumpField(tester, initialValue: stored);
      final shortened = stored.substring(0, stored.length - 1);

      await edit(tester, shortened);
      await edit(tester, '$shortened!');
      await edit(tester, '$shortened!?');

      expect(controller(tester).text, '$shortened!');
    });

    testWidgets('does not grow past it, by typing or by pasting', (tester) async {
      await pumpField(tester, initialValue: long);

      await edit(tester, '${long}b');
      await edit(tester, '${long}pasted');

      expect(controller(tester).text, long);
    });
  });

  group('S450: a field takes no more than its limit', () {
    testWidgets('keeping the ending when the edit comes without a cursor', (tester) async {
      await pumpField(tester, initialValue: 'startend');

      await edit(tester, 'start${'x' * 40}end', cursor: -1);

      expect(controller(tester).text, 'start${'x' * 12}end');
    });

    testWidgets('while a word is composed across it', (tester) async {
      await pumpField(tester, initialValue: 'a' * 19);
      await tester.showKeyboard(find.byType(TextField));
      final typed = '${'a' * 19}bc';

      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: typed,
          selection: TextSelection.collapsed(offset: typed.length),
          composing: TextRange(start: 19, end: typed.length),
        ),
      );
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: typed,
          selection: TextSelection.collapsed(offset: typed.length),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(controller(tester).text, '${'a' * 19}b');
      expect(controller(tester).value.composing, TextRange.empty);
    });

    testWidgets('when typing at the limit', (tester) async {
      await pumpField(tester, initialValue: 'a' * 20);

      await edit(tester, '${'a' * 20}b');

      expect(controller(tester).text, 'a' * 20);
      expect(changes, isEmpty);
    });

    testWidgets('when pasting in the middle, cutting the paste and not the text', (tester) async {
      await pumpField(tester, initialValue: 'startend');

      await edit(tester, 'start${'x' * 40}end', cursor: 45);

      expect(controller(tester).text, 'start${'x' * 12}end');
      expect(controller(tester).selection.end, 17);
    });

    testWidgets('when pasting the text that follows the cursor', (tester) async {
      await pumpField(tester, initialValue: 'ab', limit: 4);

      await edit(tester, 'ababab', cursor: 4);

      expect(controller(tester).text, 'abab');
    });

    testWidgets('counting an emoji as the server does, never splitting one', (tester) async {
      await pumpField(tester, limit: 3);

      await edit(tester, '😀😀😀😀');

      expect(controller(tester).text, '😀😀😀');
    });
  });

  group('S451: the counter', () {
    testWidgets('shows only when fewer than a tenth is left', (tester) async {
      await pumpField(tester, limit: 100, initialValue: 'a' * 90);
      expect(find.textContaining('/100'), findsNothing);

      await edit(tester, 'a' * 91);

      expect(find.text(l10n(tester).fieldCounter(91, 100)), findsOneWidget);
    });

    testWidgets('is announced once, by a text that does not change with typing', (tester) async {
      await pumpField(tester, limit: 100, initialValue: 'a' * 91);
      final near = find.bySemanticsLabel(l10n(tester).fieldLimitNear);

      expect(tester.getSemantics(near), isSemantics(isLiveRegion: true));
      await edit(tester, 'a' * 95);

      expect(tester.getSemantics(near), isSemantics(isLiveRegion: true));
      expect(
        tester.getSemantics(find.text(l10n(tester).fieldCounter(95, 100))),
        isSemantics(
          label: l10n(tester).fieldCounterSemantics(95, 100),
          isLiveRegion: false,
        ),
      );
    });

    testWidgets('of an over-limit text is shown, at large type too', (tester) async {
      await pumpField(tester, initialValue: 'a' * 30, textScale: 2);

      expect(find.text(l10n(tester).fieldCounter(30, 20)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
