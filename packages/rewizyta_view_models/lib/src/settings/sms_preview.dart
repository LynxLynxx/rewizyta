import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The placeholders the reminder renderer fills in (docs/PRD.md, "SMS
/// reminders"), in the order the chips offer them.
const smsPlaceholders = ['imie', 'usluga', 'termin', 'firma', 'telefon'];

/// [template] the way a client will read it: the placeholders replaced by
/// sample values, and by [business] and [phone] as the user has typed them.
/// An unknown `{word}` stays as it is, so a typo shows.
String smsPreview(
  AppLocalizations l10n,
  String template, {
  required String business,
  required String phone,
}) {
  final values = {
    'imie': l10n.settingsSampleName,
    'usluga': l10n.settingsSampleService,
    'termin': l10n.settingsSampleDate,
    'firma': business.trim(),
    'telefon': phone.trim(),
  };
  return template.replaceAllMapped(
    RegExp(r'\{(\w+)\}'),
    (match) => values[match[1]] ?? match[0]!,
  );
}
