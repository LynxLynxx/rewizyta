import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));

  test('fills the placeholders with samples and what the user typed', () {
    final preview = smsPreview(
      l10n,
      'Dzień dobry {imie}, {usluga} – {termin}. Tel. {telefon}. {firma}',
      business: ' Kominiarstwo Nowak ',
      phone: '601 234 567',
    );

    expect(
      preview,
      'Dzien dobry Jan, przeglad kominiarski - 14.10.2026. Tel. 601 234 567. Kominiarstwo Nowak',
    );
  });

  test('fills a placeholder the user left empty with nothing, and repeats it', () {
    expect(smsPreview(l10n, '{firma}|{firma}', business: '', phone: ''), '|');
  });

  test('leaves an unknown placeholder as typed, so a typo shows', () {
    expect(smsPreview(l10n, '{imię} {imie}', business: '', phone: ''), '{imie} Jan');
  });

  test('offers the five placeholders the renderer knows', () {
    expect(smsPlaceholders, ['imie', 'usluga', 'termin', 'firma', 'telefon']);
  });

  test('the view model counts the text and marks it too long past three SMS', () {
    expect(
      SmsPreviewViewModel.of('a' * 459),
      SmsPreviewViewModel(text: 'a' * 459, characters: 459, segments: 3, isTooLong: false),
    );
    expect(
      SmsPreviewViewModel.of('a' * 460),
      SmsPreviewViewModel(text: 'a' * 460, characters: 460, segments: 4, isTooLong: true),
    );
  });

  testWidgets('every validation error has a message', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('pl'),
        delegates: AppLocalizations.localizationsDelegates,
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );

    for (final error in ProfileValidationError.values) {
      expect(error.localizedMessage(context), isNotEmpty, reason: '$error');
    }
    expect(
      ProfileValidationError.slotsPerDayInvalid.localizedMessage(context),
      'Wpisz liczbę od 1 do 24.',
    );
  });
}
