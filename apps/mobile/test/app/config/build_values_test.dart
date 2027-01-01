import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every build value the app reads, with the reason it may be public: each of them can be read
/// out of the installed app. A value that must stay private belongs behind an edge function.
const _publicValues = {
  'SUPABASE_URL': 'the address every request goes to',
  'SUPABASE_PUBLISHABLE_KEY': 'made to ship in apps; row level security decides what it opens',
  'POSTHOG_API_KEY': 'a project key, made to ship in apps',
  'POSTHOG_HOST': 'the address events are sent to',
};

void main() {
  test('S432: the app reads only the listed build values, all in AppConfig', () {
    // `.fromEnvironment(` too, the dot shorthand; `AppConfig.fromEnvironment()` has no argument.
    final read = RegExp(r'\b(?:from|has)Environment\(\s*([^\s,)][^,)]*)');
    final found = <String>{};
    final elsewhere = <String>[];
    final libs = [
      Directory('lib'),
      for (final package in Directory('../../packages').listSync().whereType<Directory>())
        Directory('${package.path}/lib'),
    ];
    for (final lib in libs.where((lib) => lib.existsSync())) {
      for (final file in lib.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final source = file.readAsStringSync();
        final names = [for (final match in read.allMatches(source)) match[1]!.trim()];
        found.addAll(names);
        if ((names.isNotEmpty && file.path != 'lib/app/config/app_config.dart') ||
            source.contains('Platform.environment')) {
          elsewhere.add(file.path);
        }
      }
    }

    expect(found, {for (final name in _publicValues.keys) "'$name'"});
    expect(elsewhere, isEmpty, reason: 'build values are read in AppConfig only');
  });
}
