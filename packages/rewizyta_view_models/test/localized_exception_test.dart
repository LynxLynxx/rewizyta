import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  testWidgets('every account failure maps to its message', (tester) async {
    await tester.pumpWidget(
      Localizations(
        locale: const Locale('pl'),
        delegates: AppLocalizations.localizationsDelegates,
        child: Builder(
          builder: (context) {
            final l10n = context.l10n;
            for (final (failure, message) in [
              (AccountFailure.offline, l10n.errorOffline),
              (AccountFailure.unauthorized, l10n.errorSessionExpired),
              (AccountFailure.reauthenticationRequired, l10n.errorSessionExpired),
              (AccountFailure.notFound, l10n.errorClientNotFound),
              (AccountFailure.server, l10n.errorAuthUnknown),
            ]) {
              final exception = LocalizedException.create(AccountFailedException(failure));
              expect(exception, LocalizedAccountFailedException(failure));
              expect(exception.message(context), message);
            }
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  });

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
      'Nie udało się dokończyć zmiany hasła. Spróbuj ponownie. '
      'Jeśli obecne hasło nie pasuje, użyj nowego.',
    );
  });

  testWidgets('S321 an unconfirmed deletion says what failed and what to do', (tester) async {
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

    final exception = LocalizedException.create(const DeletionUnconfirmedException());

    expect(exception, const LocalizedDeletionUnconfirmedException());
    expect(
      exception.message(context),
      'Nie udało się dokończyć usuwania konta. Sprawdź internet i spróbuj ponownie.',
    );
  });
}
