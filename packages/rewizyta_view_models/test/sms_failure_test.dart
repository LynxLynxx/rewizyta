import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));

  test('S251: every failure reason has its own label', () {
    expect(
      {for (final failure in SmsFailure.values) failure: failure.localizedLabel(l10n)},
      {
        SmsFailure.foreignNumber: l10n.smsFailedForeign,
        SmsFailure.tooLong: l10n.smsFailedTooLong,
        SmsFailure.expired: l10n.smsFailedExpired,
        SmsFailure.undelivered: l10n.smsFailedUndelivered,
      },
    );
  });
}
