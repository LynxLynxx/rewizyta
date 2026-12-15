import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/sms/sms_sheet.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../helpers/fake_url_launcher.dart';
import '../../helpers/pump_app.dart';

void main() {
  group('smsUri', () {
    test('on Android puts the encoded body after ?, spaces as %20, not +', () {
      expect(
        smsUri('+48601234567', 'Dzień dobry, 12.01 & więcej', TargetPlatform.android).toString(),
        'sms:+48601234567?body=Dzie%C5%84%20dobry%2C%2012.01%20%26%20wi%C4%99cej',
      );
    });

    test('on iOS puts the body after &', () {
      expect(
        smsUri('+48601234567', 'Tak', TargetPlatform.iOS).toString(),
        'sms:+48601234567&body=Tak',
      );
    });

    test('opens the bare thread for a blank body', () {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        expect(smsUri('+48601234567', '  ', platform).toString(), 'sms:+48601234567');
      }
    });
  });

  group(SmsSheet, () {
    late FakeUrlLauncher launcher;

    setUp(() {
      launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
    });

    Future<void> open(WidgetTester tester, {String text = 'Dzień dobry'}) async {
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => SmsSheet.show(context, phone: '+48601234567', text: text),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens with the text and its length', (tester) async {
      await open(tester);

      expect(find.text('Dzień dobry'), findsOneWidget);
      expect(find.text('11 znaków · 1 SMS'), findsOneWidget);
    });

    testWidgets('counts again as the text is edited', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), 'Tak');
      await tester.pump();

      expect(find.text('3 znaki · 1 SMS'), findsOneWidget);
    });

    testWidgets('hands the edited text to the messaging app and closes', (tester) async {
      await open(tester);

      await tester.enterText(find.byType(TextField), 'Będę o 9');
      await tester.pump();
      await tester.tap(find.text('Otwórz w Wiadomościach'));
      await tester.pumpAndSettle();

      expect(launcher.launched, ['sms:+48601234567?body=B%C4%99d%C4%99%20o%209']);
      expect(find.byType(SmsSheet), findsNothing);
    });

    testWidgets('an empty text, as without a template, still opens the thread', (tester) async {
      await open(tester, text: '');

      await tester.tap(find.text('Otwórz w Wiadomościach'));
      await tester.pumpAndSettle();

      expect(launcher.launched, ['sms:+48601234567']);
    });
  });
}
