import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

import '../helpers/pump_app.dart';

void main() {
  const offline = AppConnectionState(banner: ConnectionBanner.offline);
  var taps = 0;

  setUp(() => taps = 0);

  Widget subject() => Scaffold(
    body: NeedsInternet(
      onPressed: () => taps++,
      builder: (onPressed) => FilledButton(onPressed: onPressed, child: const Text('action')),
    ),
  );

  VoidCallback? onPressed(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed;

  testWidgets('S96: online the action works and nothing stands under it', (tester) async {
    await tester.pumpApp(subject());
    await tester.tap(find.text('action'));

    expect(taps, 1);
    expect(find.text('Wymaga internetu.'), findsNothing);
  });

  testWidgets('S96: offline the builder gets null and the text stands under it', (tester) async {
    await tester.pumpApp(subject(), connection: connectionCubit(offline));

    expect(onPressed(tester), isNull);
    expect(
      tester.getTopLeft(find.text('Wymaga internetu.')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(FilledButton)).dy),
    );
  });

  testWidgets('S96: the action comes back with the connection', (tester) async {
    final connection = connectionCubit(offline);
    final states = Stream.value(const AppConnectionState()).asBroadcastStream();
    whenListen(connection, states, initialState: offline);

    await tester.pumpApp(subject(), connection: connection);
    await tester.pumpAndSettle();

    expect(onPressed(tester), isNotNull);
    expect(find.text('Wymaga internetu.'), findsNothing);
  });
}
