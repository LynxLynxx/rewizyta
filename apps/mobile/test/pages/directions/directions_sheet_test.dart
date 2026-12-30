import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../helpers/fake_url_launcher.dart';
import '../../helpers/pump_app.dart';

void main() {
  const address = 'ul. Polna 3, 37-100 Łańcut';

  group('mapsUri', () {
    test('on Android is a geo query with the address only, encoded', () {
      expect(
        mapsUri(address, TargetPlatform.android).toString(),
        'geo:0,0?q=ul.%20Polna%203%2C%2037-100%20%C5%81a%C5%84cut',
      );
    });

    test('encodes reserved characters, so the address stays one query value', () {
      expect(
        mapsUri('ul. Polna 3/5 & Co, #7+', TargetPlatform.android).toString(),
        'geo:0,0?q=ul.%20Polna%203%2F5%20%26%20Co%2C%20%237%2B',
      );
    });

    test('on iOS is Apple Maps directions to the address', () {
      expect(
        mapsUri(address, TargetPlatform.iOS).toString(),
        'https://maps.apple.com/?daddr=ul.%20Polna%203%2C%2037-100%20%C5%81a%C5%84cut',
      );
    });
  });

  group(DirectionsSheet, () {
    late FakeUrlLauncher launcher;
    late List<String> copied;

    setUp(() {
      launcher = FakeUrlLauncher();
      UrlLauncherPlatform.instance = launcher;
      copied = [];
    });

    /// The sheet opened over a Scaffold of its own, which the snackbar shows on.
    Future<void> open(WidgetTester tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => DirectionsSheet.show(context, address: address),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the address and both actions', (tester) async {
      await open(tester);

      expect(find.text('Dojazd'), findsOneWidget);
      expect(find.text(address), findsOneWidget);
      expect(find.text('Otwórz w mapach'), findsOneWidget);
      expect(find.text('Kopiuj adres'), findsOneWidget);
    });

    testWidgets('Otwórz w mapach hands the address to the maps app and closes', (tester) async {
      await open(tester);

      await tester.tap(find.text('Otwórz w mapach'));
      await tester.pumpAndSettle();

      // Tests run as Android.
      expect(launcher.launched, [mapsUri(address, TargetPlatform.android).toString()]);
      expect(launcher.modes, [PreferredLaunchMode.externalApplication]);
      expect(find.byType(DirectionsSheet), findsNothing);
    });

    testWidgets('Otwórz w mapach opens Apple Maps on iOS', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await open(tester);

      await tester.tap(find.text('Otwórz w mapach'));
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;

      expect(launcher.launched, [mapsUri(address, TargetPlatform.iOS).toString()]);
      expect(launcher.modes, [PreferredLaunchMode.externalApplication]);
    });

    testWidgets('says so when no maps app takes it', (tester) async {
      launcher.fails = true;
      await open(tester);

      await tester.tap(find.text('Otwórz w mapach'));
      await tester.pumpAndSettle();

      expect(find.text('Nie udało się otworzyć aplikacji telefonu.'), findsOneWidget);
    });

    testWidgets('Kopiuj adres copies the address, closes and says so', (tester) async {
      await open(tester);

      await tester.tap(find.text('Kopiuj adres'));
      await tester.pumpAndSettle();

      expect(copied, [address]);
      expect(find.byType(DirectionsSheet), findsNothing);
      expect(find.text('Skopiowano adres.'), findsOneWidget);
      expect(launcher.launched, isEmpty);
    });

    for (final (moment, isGone) in [('while the sheet closes', false), ('after it closed', true)]) {
      testWidgets('a copy ending $moment leaves the opener', (tester) async {
        await open(tester);
        final clipboard = Completer<void>();
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') await clipboard.future;
            return null;
          },
        );

        final l10n = tester.element(find.byType(DirectionsSheet)).l10n;
        await tester.tap(find.text(l10n.directionsCopyAddress));
        await tester.binding.handlePopRoute();
        await tester.pump();
        if (isGone) await tester.pumpAndSettle();
        expect(find.byType(DirectionsSheet), isGone ? findsNothing : findsOneWidget);
        clipboard.complete();
        await tester.pumpAndSettle();

        expect(find.byType(DirectionsSheet), findsNothing);
        expect(find.text('open'), findsOneWidget);
        expect(
          find.text(tester.element(find.text('open')).l10n.directionsAddressCopied),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
