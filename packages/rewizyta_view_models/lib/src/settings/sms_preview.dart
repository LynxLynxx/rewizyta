import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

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

/// [template] the way a client will read an automatic reminder: the
/// placeholders replaced by sample values, and by [business] and [phone] as the
/// user has typed them, all in plain letters.
String smsPreview(
  AppLocalizations l10n,
  String template, {
  required String business,
  required String phone,
}) {
  return plainSms(
    fillSmsTemplate(template, {
      'imie': l10n.settingsSampleName,
      'usluga': l10n.settingsSampleService,
      'termin': l10n.settingsSampleDate,
      'firma': business.trim(),
      'telefon': phone.trim(),
    }),
  );
}

/// What the preview card shows: the rendered [text] and the length it costs.
final class const SmsPreviewViewModel({
  required final String text,
  required final int characters,
  required final int segments,
  required final bool isTooLong,
}) with Equatable {
  factory of(String text) {
    final length = SmsLength.of(text);
    return SmsPreviewViewModel(
      text: text,
      characters: length.characters,
      segments: length.segments,
      isTooLong: length.isTooLong,
    );
  }

  /// For widgets, which do not see `SmsLength`.
  static const maxSegments = SmsLength.maxSegments;

  @override
  List<Object?> get props => [text, characters, segments, isTooLong];
}
