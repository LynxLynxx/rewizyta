import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_equipment_card.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

void main() {
  const name = 'Inspection of chimney and ventilation flues';
  const lastVisit = '02.11.2022';
  const nextDue = '02.11.2023';

  // With the test font every glyph is a square, so a label and a date would
  // not share a line even at the default size.
  setUpAll(() async {
    for (final (family, file) in [
      (AppFonts.sans, 'IBMPlexSans-Regular'),
      (AppFonts.mono, 'IBMPlexMono-Regular'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
  });

  Future<void> pumpCard(WidgetTester tester, {required double textScale}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpApp(
      const Scaffold(
        body: SingleChildScrollView(
          // The horizontal padding of the client page.
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: ClientEquipmentCard(
            equipment: ClientEquipmentViewModel(
              id: 'e1',
              status: DueStatusViewModel(kind: DueStatusKind.overdue, count: 1234),
              serviceType: ServiceTypeViewModel(id: 's1', name: name, cycleMonths: 12),
              label: 'Kitchen',
              lastVisitLabel: lastVisit,
              nextDueLabel: nextDue,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('at twice the text size the dates stay on the card', (tester) async {
    await pumpCard(tester, textScale: 2);

    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byType(Card));
    for (final date in [lastVisit, nextDue]) {
      final rect = tester.getRect(find.text(date));
      expect(card.expandToInclude(rect), card);
      expect(
        (Offset.zero & const Size(360, 640)).expandToInclude(rect),
        Offset.zero & const Size(360, 640),
      );
    }
    final title = tester.getRect(find.text(name));
    final tag = tester.getRect(find.byType(DueStatusTag));
    expect(tag.top, greaterThanOrEqualTo(title.bottom));
    expect(tag.left, title.left);
    expect(tag.width, lessThan(card.width - 2 * AppSpacing.md));
  });

  testWidgets('at the default text size label and date share a line', (tester) async {
    await pumpCard(tester, textScale: 1);

    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byType(Card));
    final l10n = tester.element(find.byType(ClientEquipmentCard)).l10n;
    for (final (label, date) in [
      (l10n.clientFormLastVisit, lastVisit),
      (l10n.clientFormNextDue, nextDue),
    ]) {
      final labelRect = tester.getRect(find.text(label));
      final dateRect = tester.getRect(find.text(date));
      expect(dateRect.center.dy, moreOrLessEquals(labelRect.center.dy, epsilon: 1));
      expect(dateRect.left, greaterThan(labelRect.right));
      expect(dateRect.right, moreOrLessEquals(card.right - AppSpacing.md));
    }
    final title = tester.getRect(find.text(name));
    final tag = tester.getRect(find.byType(DueStatusTag));
    expect(tag.left, greaterThanOrEqualTo(title.right));
    expect(tag.top, title.top);
  });
}
