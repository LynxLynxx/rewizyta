import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));

  test('names the e-mail and the code in Polish, the code with its digit count', () {
    expect(
      SignInFieldError.emailInvalid.localizedMessage(l10n),
      'Wpisz e-mail jak jan@example.pl.',
    );
    expect(SignInFieldError.codeInvalid.localizedMessage(l10n), 'Wpisz 6-cyfrowy kod.');
  });
}
