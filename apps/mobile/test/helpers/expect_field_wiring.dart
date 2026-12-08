import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// The form's text fields, in order, each start with their key in [fields] and
/// write through its value.
Future<void> expectFieldWiring(
  WidgetTester tester,
  Map<String, void Function(String)> fields,
) async {
  final all = find.byType(TextFormField);
  expect(all, findsNWidgets(fields.length));
  for (final (index, MapEntry(key: initial, value: write)) in fields.entries.indexed) {
    expect(tester.widget<TextFormField>(all.at(index)).initialValue, initial);
    await tester.enterText(all.at(index), '$initial 1');
    verify(() => write('$initial 1')).called(1);
  }
}
