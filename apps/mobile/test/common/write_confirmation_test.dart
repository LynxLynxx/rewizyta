import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

import '../helpers/pump_app.dart';

void main() {
  Future<void> confirm(
    WidgetTester tester,
    String text, {
    required bool isOffline,
    VoidCallback? onUndo,
  }) async {
    await tester.pumpApp(
      const Scaffold(),
      connection: connectionCubit(
        AppConnectionState(banner: isOffline ? ConnectionBanner.offline : ConnectionBanner.none),
      ),
    );
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .showWriteConfirmation(text, onUndo: onUndo);
    await tester.pumpAndSettle();
  }

  for (final (text, offline) in [
    ('Zapisano wizytę.', 'Zapisano wizytę. Wyślemy, gdy wróci zasięg.'),
    ('Trasa ułożona', 'Trasa ułożona. Wyślemy, gdy wróci zasięg.'),
  ]) {
    testWidgets('"$text" stays as it is online', (tester) async {
      await confirm(tester, text, isOffline: false);

      expect(find.text(text), findsOneWidget);
      expect(find.byType(SnackBarAction), findsNothing);
    });

    testWidgets('"$text" says offline when it goes out, after one full stop', (tester) async {
      await confirm(tester, text, isOffline: true);

      expect(find.text(offline), findsOneWidget);
      expect(find.byType(SnackBarAction), findsNothing);
    });
  }

  for (final isOffline in [false, true]) {
    testWidgets('Cofnij undoes, ${isOffline ? 'offline' : 'online'}', (tester) async {
      var undone = 0;
      await confirm(tester, 'Usunięto wizytę.', isOffline: isOffline, onUndo: () => undone++);

      await tester.tap(find.text('Cofnij'));

      expect(undone, 1);
    });
  }

  testWidgets('a toast with Cofnij goes away on its own', (tester) async {
    await confirm(tester, 'Usunięto wizytę.', isOffline: false, onUndo: () {});

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
  });
}
