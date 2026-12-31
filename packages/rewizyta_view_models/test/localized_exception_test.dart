import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  test('create maps an auth failure to its localized exception', () {
    expect(
      LocalizedException.create(const AuthFailedException(AuthFailure.invalidCode)),
      const LocalizedAuthFailedException(AuthFailure.invalidCode),
    );
  });

  test('create maps a catalogue that has not synced yet', () {
    expect(
      LocalizedException.create(const CatalogNotSyncedException()),
      const LocalizedCatalogNotSyncedException(),
    );
  });

  test('create maps an unavailable geocoder', () {
    expect(
      LocalizedException.create(const GeocoderUnavailableException()),
      const LocalizedGeocoderUnavailableException(),
    );
  });

  testWidgets('every auth failure has its own message; offline needs the internet', (
    tester,
  ) async {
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

    final messages = [
      for (final failure in AuthFailure.values)
        LocalizedAuthFailedException(failure).message(context),
    ];

    expect(messages, everyElement(isNotEmpty));
    expect(messages.toSet(), hasLength(messages.length));
    expect(
      const LocalizedAuthFailedException(AuthFailure.offline).message(context),
      'Wymaga internetu.',
    );
    // S311
    expect(
      const LocalizedAuthFailedException(AuthFailure.passwordUnconfirmed).message(context),
      'Nie wiemy, czy hasło się zmieniło. Spróbuj ponownie. '
      'Jeśli obecne hasło nie pasuje, działa już nowe.',
    );
  });
}
