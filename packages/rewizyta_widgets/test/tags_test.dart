import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import 'helpers/pump_app.dart';

void main() {
  final colors = AppTheme.light().extension<AppColors>()!;

  Color? background(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(StatusTag), matching: find.byType(DecoratedBox)),
    );
    return (box.decoration as BoxDecoration).color;
  }

  testWidgets('DueStatusTag colours by kind', (tester) async {
    for (final (kind, expected) in [
      (DueStatusKind.overdue, colors.overdueBackground),
      (DueStatusKind.today, colors.soonBackground),
      (DueStatusKind.soon, colors.soonBackground),
      (DueStatusKind.later, colors.laterBackground),
      (DueStatusKind.none, colors.laterBackground),
    ]) {
      await tester.pumpApp(
        Scaffold(
          body: DueStatusTag(status: DueStatusViewModel(kind: kind, count: 2)),
        ),
      );

      expect(background(tester), expected, reason: '$kind');
    }
  });

  testWidgets('S166: SmsStatusTag says and colours each status', (tester) async {
    for (final (status, text, fill, ink) in [
      (SmsStatus.waiting, 'SMS czeka na wysłanie', colors.laterBackground, colors.laterForeground),
      (SmsStatus.sent, 'SMS wysłany', colors.doneBackground, colors.doneForeground),
      (SmsStatus.delivered, 'SMS dostarczony', colors.doneBackground, colors.doneForeground),
      (SmsStatus.failed, 'SMS nie dotarł', colors.overdueBackground, colors.overdueForeground),
    ]) {
      await tester.pumpApp(Scaffold(body: SmsStatusTag(status: status)));

      expect(tester.widget<Text>(find.text(text)).style?.color, ink, reason: '$status');
      expect(background(tester), fill, reason: '$status');
    }
  });

  testWidgets('BookingTag says when, on the done colour', (tester) async {
    await tester.pumpApp(
      Scaffold(body: BookingTag(startsAt: DateTime(2026, 9, 28, 9, 30).toUtc())),
    );

    expect(find.text('umówiony pn 28.09, 09:30'), findsOneWidget);
    expect(background(tester), colors.doneBackground);
  });
}
