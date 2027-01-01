import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_card_header.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

void main() {
  const size = Size(360, 1600);

  // With the test font every glyph is a square. The button labels are
  // SemiBold, so every weight is loaded, as in the app.
  setUpAll(() async {
    final sans = FontLoader(AppFonts.sans);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      sans.addFont(rootBundle.load('assets/fonts/IBMPlexSans-$weight.ttf'));
    }
    await sans.load();
    await (FontLoader(
      AppFonts.mono,
    )..addFont(rootBundle.load('assets/fonts/IBMPlexMono-Regular.ttf'))).load();
  });

  Future<void> pumpHeader(
    WidgetTester tester, {
    required double textScale,
    DateTime? bookingAt,
    bool remindersEnabled = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpApp(
      Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              // The padding of the client card.
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              sliver: SliverClientCardHeader(
                client: ClientDetailViewModel(
                  id: 'c1',
                  name: 'Jan Kowalski',
                  phone: '+48601234567',
                  phoneLabel: '+48 601 234 567',
                  addressLabel: 'Kwiatowa 1, Kraków',
                  note: null,
                  bookingAt: bookingAt,
                  remindersEnabled: remindersEnabled,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Finder button(String label) =>
      find.ancestor(of: find.text(label), matching: find.bySubtype<OutlinedButton>());

  testWidgets('S466: the reminders-off line fits at text scale 2.0', (tester) async {
    await pumpHeader(tester, textScale: 2, remindersEnabled: false);

    expect(tester.takeException(), isNull);
    final l10n = tester.element(find.byType(SliverClientCardHeader)).l10n;
    final rect = tester.getRect(find.text(l10n.clientRemindersOff));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(size.width));
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    for (final bookingAt in [null, DateTime(2027, 1, 15, 10)]) {
      testWidgets('at text scale $scale, booked at $bookingAt, the labels stay whole', (
        tester,
      ) async {
        await pumpHeader(tester, textScale: scale, bookingAt: bookingAt);

        expect(tester.takeException(), isNull);
        final l10n = tester.element(find.byType(SliverClientCardHeader)).l10n;
        // One word of three letters: the height of a single line.
        final line = tester.getSize(find.text(l10n.clientSms)).height;
        for (final label in [
          l10n.clientCall,
          l10n.clientSms,
          l10n.directions,
          if (bookingAt == null) l10n.bookingOpen else l10n.bookingChange,
        ]) {
          final text = tester.getRect(find.text(label));
          final rect = tester.getRect(button(label));
          expect(text.height, line, reason: '$label wraps');
          expect(rect.expandToInclude(text), rect, reason: label);
          expect(rect.left, greaterThanOrEqualTo(0), reason: label);
          expect(rect.right, lessThanOrEqualTo(size.width), reason: label);
        }

        final call = tester.getRect(button(l10n.clientCall));
        final sms = tester.getRect(button(l10n.clientSms));
        if (scale > 1.3) {
          expect(sms.top, greaterThanOrEqualTo(call.bottom));
          expect(sms.left, call.left);
        } else {
          expect(sms.top, call.top);
          expect(sms.left, greaterThan(call.right));
        }
        expect(sms.width, moreOrLessEquals(call.width));
      });
    }
  }
}
