import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the bundled notices name SQLCipher, OpenSSL and IBM Plex', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final data = await rootBundle.load('NOTICES.Z');
    final notices = utf8.decode(gzip.decode(Uint8List.sublistView(data)));

    // Split the way `ServicesBinding` does for the licence page.
    final entries = [
      for (final entry in notices.split('\n${'-' * 80}\n'))
        if (entry.indexOf('\n\n') case final split when split >= 0)
          (names: entry.substring(0, split).split('\n'), text: entry.substring(split + 2)),
    ];
    List<String> namesOf(String start) =>
        entries.singleWhere((entry) => entry.text.startsWith(start)).names;

    expect(namesOf('Copyright (c) 2025, ZETETIC LLC'), ['SQLCipher']);
    expect(namesOf('Copyright © 2017 IBM Corp.'), ['IBM Plex Sans', 'IBM Plex Mono']);
    expect(entries.expand((entry) => entry.names), contains('OpenSSL'));
  });
}
