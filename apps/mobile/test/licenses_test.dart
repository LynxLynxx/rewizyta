import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the bundled notices name SQLCipher, OpenSSL, IBM Plex and the Android libraries', () async {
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
    String textOf(String name) => entries.singleWhere((entry) => entry.names.contains(name)).text;
    expect(
      textOf('androidx.core:core'),
      allOf(contains('Apache License'), contains('Version 2.0, January 2004')),
    );
    expect(textOf('com.posthog:posthog-android'), contains('Copyright (c) [2023] [PostHog]'));

    // `OFL.txt` is CRLF under an LF name header: the licence page's own
    // paragraph parser has to cope with both.
    for (final start in ['Copyright (c) 2025, ZETETIC LLC', 'Copyright © 2017 IBM Corp.']) {
      final entry = entries.singleWhere((entry) => entry.text.startsWith(start));
      final paragraphs = [
        for (final paragraph in LicenseEntryWithLineBreaks(entry.names, entry.text).paragraphs)
          paragraph.text,
      ];
      expect(paragraphs.first, startsWith(start));
      expect(paragraphs, everyElement(isNot(contains('\r'))));
    }
  });
}
