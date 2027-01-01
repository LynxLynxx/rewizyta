import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('S450: every text input of the app takes the limit of a LimitedField', () {
    final input = RegExp(r'\bText(Form)?Field\(');
    final limited = RegExp(r'inputFormatters: formatters\b');
    final files = [
      for (final root in ['lib', '../../packages/rewizyta_widgets/lib'])
        ...Directory(root)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
    ];
    var inputs = 0;

    for (final file in files) {
      final source = file.readAsStringSync();
      final found = input.allMatches(source).length;
      inputs += found;
      expect(limited.allMatches(source), hasLength(found), reason: file.path);
    }

    expect(inputs, greaterThan(0));
  });
}
