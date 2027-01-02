import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../helpers/pump_app.dart';

void main() {
  late TextEditingController name;
  late FocusNode nameFocus;
  late FocusNode noteFocus;
  late int presses;

  setUp(() {
    name = TextEditingController();
    nameFocus = FocusNode();
    noteFocus = FocusNode();
    presses = 0;
  });

  tearDown(() {
    name.dispose();
    nameFocus.dispose();
    noteFocus.dispose();
  });

  // pumpApp has its own MaterialApp, so only the real App has the builder under test.
  Future<void> pumpRealApp(WidgetTester tester, Widget body) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(body: body),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await tester.pumpAndSettle();
  }

  Widget nameField() => TextField(controller: name, focusNode: nameFocus);

  Future<void> typeName(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'Jan');
    await tester.pump();
    expect(nameFocus.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  }

  void expectKeyboardClosed(WidgetTester tester) {
    expect(nameFocus.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(name.text, 'Jan');
  }

  testWidgets('a tap on an empty place removes the focus and keeps the text', (tester) async {
    await pumpRealApp(tester, Align(alignment: Alignment.topCenter, child: nameField()));
    await typeName(tester);

    await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
    await tester.pump();

    expectKeyboardClosed(tester);
  });

  testWidgets('one tap runs a button and one tap moves the focus to another field', (tester) async {
    await pumpRealApp(
      tester,
      Column(
        children: [
          nameField(),
          TextField(focusNode: noteFocus),
          TextButton(onPressed: () => presses++, child: const Text('save')),
        ],
      ),
    );
    await typeName(tester);

    // Held past the tap-down deadline, so a handler on tap down would fire too.
    final press = await tester.startGesture(tester.getCenter(find.text('save')));
    await tester.pump(const Duration(milliseconds: 200));
    await press.up();
    await tester.pump();

    expect(presses, 1);
    expect(nameFocus.hasFocus, isTrue);

    await tester.tap(find.byType(TextField).last);
    await tester.pump();

    expect(noteFocus.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a tap on an empty place in a bottom sheet keeps the sheet open', (tester) async {
    await pumpRealApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppSheet<void>(
            context,
            builder: (context) => SizedBox(
              height: 300,
              child: Align(alignment: Alignment.topCenter, child: nameField()),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await typeName(tester);

    await tester.tapAt(tester.getCenter(find.byType(BottomSheet)));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expectKeyboardClosed(tester);
  });

  testWidgets('a screen without an app bar has a transparent status bar with dark icons', (
    tester,
  ) async {
    // The last style set stays across tests, so start from another one.
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

    await pumpRealApp(tester, const Center(child: Text('plain')));

    final style = SystemChrome.latestStyle;
    expect(style?.statusBarColor?.a, 0);
    expect(style?.statusBarIconBrightness, Brightness.dark);
    expect(style?.statusBarBrightness, Brightness.light);
  });

  testWidgets('a region deeper in the tree overrides the status bar style', (tester) async {
    await pumpRealApp(
      tester,
      const AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: SizedBox.expand(),
      ),
    );

    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('the detector adds no tap action to the semantics tree', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpRealApp(tester, const Center(child: Text('plain')));

    expect(find.semantics.byAction(SemanticsAction.tap), findsNothing);
    semantics.dispose();
  });
}
