import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import 'helpers/pump_app.dart';

void main() {
  testWidgets('SectionLabel upper-cases its text', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        body: SectionLabel(text: 'Historia', color: Color(0xFF000000)),
      ),
    );

    expect(find.text('HISTORIA'), findsOneWidget);
  });

  testWidgets('EmptyMessage centres under a Center and shows its action', (tester) async {
    await tester.pumpApp(
      Scaffold(
        body: Center(
          child: EmptyMessage(
            text: 'Pusto',
            action: TextButton(onPressed: () {}, child: const Text('Dalej')),
          ),
        ),
      ),
    );

    expect(find.text('Dalej'), findsOneWidget);
    expect(tester.getCenter(find.byType(EmptyMessage)), tester.getCenter(find.byType(Scaffold)));
  });

  testWidgets('EmptyMessage without an action does not overflow a short space', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        // 60 minus the padding is less than one line of text.
        body: SizedBox(height: 60, child: EmptyMessage(text: 'Pusto')),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('LabelValueRow puts the value in the mono font', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        body: LabelValueRow(label: 'Następny', value: '01.02.2027', style: TextStyle(fontSize: 15)),
      ),
    );

    expect(tester.widget<Text>(find.text('01.02.2027')).style?.fontFamily, AppFonts.mono);
  });

  testWidgets('LabelValueRow keeps the mono font without a style', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        body: LabelValueRow(label: 'Następny', value: '01.02.2027'),
      ),
    );

    expect(tester.widget<Text>(find.text('01.02.2027')).style?.fontFamily, AppFonts.mono);
  });

  testWidgets('LabeledField merges the label with its field', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        body: LabeledField(label: 'Telefon', child: TextField()),
      ),
    );

    expect(
      tester.getSemantics(find.byType(TextField)),
      isSemantics(label: 'Telefon', isTextField: true),
    );
  });

  testWidgets('NextDueBox sits on the soon colour', (tester) async {
    await tester.pumpApp(const Scaffold(body: NextDueBox(child: Text('x'))));

    final box = tester.widget<DecoratedBox>(
      find.ancestor(of: find.text('x'), matching: find.byType(DecoratedBox)).first,
    );
    expect(
      (box.decoration as BoxDecoration).color,
      AppTheme.light().extension<AppColors>()!.soonBackground,
    );
  });

  testWidgets('BackLink pops, and reads only the word aloud', (tester) async {
    await tester.pumpApp(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (context) => const Scaffold(body: BackLink())),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Wstecz'));
    await tester.pumpAndSettle();

    expect(find.byType(BackLink), findsNothing);
  });

  testWidgets('showAppSheet completes with what the sheet pops', (tester) async {
    String? result;
    await tester.pumpApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showAppSheet<String>(
            context,
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).pop('ok'),
              child: const Text('close'),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    expect(result, 'ok');
  });

  testWidgets('AppSheetBody stretches its children inside the sheet padding', (tester) async {
    await tester.pumpApp(const Scaffold(body: AppSheetBody(children: [Text('x')])));

    final text = tester.getRect(find.text('x'));
    final body = tester.getRect(find.byType(AppSheetBody));
    expect(text.left, body.left + AppSpacing.md);
    expect(text.right, body.right - AppSpacing.md);
    expect(text.top, body.top + AppSpacing.lg);
  });

  testWidgets('KeyboardInset lifts its child by the keyboard height', (tester) async {
    await tester.pumpApp(
      const MediaQuery(
        data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: 100)),
        child: KeyboardInset(child: SizedBox.expand()),
      ),
    );

    expect(
      tester.getBottomLeft(find.byType(SizedBox)).dy,
      tester.getBottomLeft(find.byType(KeyboardInset)).dy - 100,
    );
  });

  testWidgets('BackAppBar holds the back link and the actions', (tester) async {
    await tester.pumpApp(const Scaffold(appBar: BackAppBar(actions: [Text('Edytuj')])));

    expect(find.byType(BackLink), findsOneWidget);
    expect(find.text('Edytuj'), findsOneWidget);
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight);
  });

  testWidgets('NextDueRow names the date', (tester) async {
    await tester.pumpApp(const Scaffold(body: NextDueRow(date: '01.02.2027')));

    expect(find.text('Następny przegląd'), findsOneWidget);
    expect(find.text('01.02.2027'), findsOneWidget);
  });

  testWidgets('PriceField reports typing and shows the error when invalid', (tester) async {
    final typed = <String>[];
    await tester.pumpApp(
      Scaffold(
        body: PriceField(
          label: 'Cena',
          initialValue: '180',
          isInvalid: true,
          onChanged: typed.add,
        ),
      ),
    );
    final l10n = tester.element(find.byType(PriceField)).l10n;

    expect(find.text('180'), findsOneWidget);
    expect(find.text(l10n.visitPriceInvalid), findsOneWidget);
    await tester.enterText(find.byType(TextField), '200');
    expect(typed, ['200']);
  });

  testWidgets('FieldLabel keeps its gap to what follows', (tester) async {
    await tester.pumpApp(
      const Scaffold(
        body: Center(child: FieldLabel(label: 'Usługa')),
      ),
    );

    expect(
      tester.getSize(find.byType(FieldLabel)).height,
      tester.getSize(find.text('Usługa')).height + 6,
    );
  });

  testWidgets('BottomHairline draws only a bottom border', (tester) async {
    await tester.pumpApp(const Scaffold(body: BottomHairline(child: Text('x'))));

    final box = tester.widget<DecoratedBox>(
      find.ancestor(of: find.text('x'), matching: find.byType(DecoratedBox)).first,
    );
    final border = (box.decoration as BoxDecoration).border! as Border;
    expect(border.bottom.color, AppTheme.light().colorScheme.outlineVariant);
    expect(border.top, BorderSide.none);
  });

  group('ChipStrip', () {
    Widget label(BuildContext context, String top, String bottom) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(top, style: context.textTheme.labelMedium),
        Text(bottom, style: context.textTheme.titleMedium),
      ],
    );

    Widget strip(int count) => Scaffold(
      body: Builder(
        builder: (context) => Align(
          alignment: Alignment.topCenter,
          child: ChipStrip(
            itemCount: count,
            padding: const EdgeInsets.all(8),
            prototypeLabel: label(context, ' ', ' '),
            itemBuilder: (context, index) => ChoiceChip(
              selected: index == 0,
              onSelected: (_) {},
              label: label(context, 'd$index', '$index'),
            ),
          ),
        ),
      ),
    );

    testWidgets('builds only the chips near the viewport', (tester) async {
      await tester.pumpApp(strip(200));

      expect(find.text('d0'), findsOneWidget);
      expect(find.text('d199'), findsNothing);
    });

    for (final scale in [1.0, 2.0, 3.0]) {
      testWidgets('is as tall as its chips at text scale $scale', (tester) async {
        await tester.pumpApp(strip(1), textScale: scale);

        expect(tester.takeException(), isNull);
        final chip = tester.getSize(find.byType(ChoiceChip)).height;
        expect(tester.getSize(find.byType(ChipStrip)).height, chip + 16);
        // The prototype measured what the real chip would take on its own.
        expect(
          tester.getSize(find.byType(Chip)).height,
          tester.renderObject<RenderBox>(find.byType(ChoiceChip)).getMinIntrinsicHeight(400),
        );
      });
    }
  });
}
