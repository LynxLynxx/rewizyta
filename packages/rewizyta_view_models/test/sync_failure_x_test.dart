import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));

  test('every sync failure has its own Polish message', () {
    final messages = [for (final failure in SyncFailure.values) failure.localizedMessage(l10n)];

    expect(messages, everyElement(isNotEmpty));
    expect(messages.toSet(), hasLength(messages.length));
    expect(SyncFailure.offline.localizedMessage(l10n), startsWith('Brak internetu'));
  });
}
