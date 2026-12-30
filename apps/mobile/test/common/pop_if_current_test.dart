import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/pop_if_current.dart';

void main() {
  testWidgets('does nothing once the context is gone', (tester) async {
    late BuildContext gone;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            gone = context;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());

    gone.popIfCurrent();

    expect(tester.takeException(), isNull);
  });
}
