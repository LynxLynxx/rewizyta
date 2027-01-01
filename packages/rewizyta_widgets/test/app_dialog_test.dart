import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import 'helpers/pump_app.dart';

void main() {
  Future<List<bool?>> open(WidgetTester tester, {String? cancel, double textScale = 1}) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final results = <bool?>[];
    await tester.pumpApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(
            await showDialog<bool>(
              context: context,
              builder: (context) => AppDialog(
                title: 'Tytuł okna z dłuższym pytaniem?',
                message: 'Zdanie, które zajmuje kilka linii na wąskim ekranie. ' * 4,
                action: 'Zrób to mimo wszystko',
                cancel: cancel,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
      textScale: textScale,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  Future<void> press(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('one action, across the dialog, pops true', (tester) async {
    final results = await open(tester);

    expect(find.byType(TextButton), findsOneWidget, reason: 'only the opener');
    // 360 less the insets and the padding on both sides.
    expect(tester.getSize(find.byType(FilledButton)).width, 360 - 2 * 24 - 2 * 20);
    await press(tester, find.byType(FilledButton));

    expect(results, [true]);
  });

  testWidgets('cancel sits under the action and pops false', (tester) async {
    final results = await open(tester, cancel: 'Anuluj');
    final cancel = find.widgetWithText(TextButton, 'Anuluj');

    expect(
      tester.getTopLeft(cancel).dy,
      greaterThan(tester.getBottomLeft(find.byType(FilledButton)).dy),
    );
    expect(tester.getSize(cancel).width, tester.getSize(find.byType(FilledButton)).width);
    await press(tester, cancel);

    expect(results, [false]);
  });

  testWidgets('scrolls to every button at font scale 2.0 on a narrow screen', (tester) async {
    final results = await open(tester, cancel: 'Anuluj', textScale: 2);

    expect(tester.takeException(), isNull);
    // The padding stays at 20 however large the text is.
    expect(tester.getTopLeft(find.text('Tytuł okna z dłuższym pytaniem?')).dx, 24 + 20);
    await press(tester, find.widgetWithText(TextButton, 'Anuluj'));

    expect(results, [false]);
  });
}
