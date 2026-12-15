import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The placeholders the reminder renderer fills in (docs/PRD.md, "SMS
/// reminders"), in the order the chips offer them.
const smsPlaceholders = ['imie', 'usluga', 'termin', 'firma', 'telefon'];

/// [template] with each `{word}` replaced by its entry in [values]. A
/// placeholder without a value, or an unknown `{word}`, stays as it is, so a
/// typo or a missing value shows.
String fillSmsTemplate(String template, Map<String, String?> values) {
  return template.replaceAllMapped(
    RegExp(r'\{(\w+)\}'),
    (match) => values[match[1]] ?? match[0]!,
  );
}

/// [template] the way a client will read it: the placeholders replaced by
/// sample values, and by [business] and [phone] as the user has typed them.
String smsPreview(
  AppLocalizations l10n,
  String template, {
  required String business,
  required String phone,
}) {
  return fillSmsTemplate(template, {
    'imie': l10n.settingsSampleName,
    'usluga': l10n.settingsSampleService,
    'termin': l10n.settingsSampleDate,
    'firma': business.trim(),
    'telefon': phone.trim(),
  });
}
