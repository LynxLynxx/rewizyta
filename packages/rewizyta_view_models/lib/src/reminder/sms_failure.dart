import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// Why an SMS reminder failed, as far as the user can be told. The raw
/// `Reminder.error` is the server's or the gateway's and is never shown.
enum SmsFailure() {
  foreignNumber,
  tooLong,
  expired,
  undelivered;

  /// Null when [reminder] did not fail or nothing says why.
  static SmsFailure? fromDomain(Reminder reminder) {
    if (reminder.status != ReminderStatus.failed) return null;
    return switch (reminder.error) {
      'unsupported_number' => foreignNumber,
      'too_long' => tooLong,
      'expired' => expired,
      _ => reminder.sentAt == null ? null : undelivered,
    };
  }

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    foreignNumber => l10n.smsFailedForeign,
    tooLong => l10n.smsFailedTooLong,
    expired => l10n.smsFailedExpired,
    undelivered => l10n.smsFailedUndelivered,
  };
}
