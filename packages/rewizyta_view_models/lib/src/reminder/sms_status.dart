import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// What a list says about an SMS reminder (`docs/DESIGN_BRIEF.md`, "Status").
enum SmsStatus() {
  waiting,
  sent,
  delivered,
  failed;

  /// Null for a cancelled reminder, which has nothing to say.
  static SmsStatus? fromDomain(ReminderStatus status) => switch (status) {
    ReminderStatus.pending => waiting,
    ReminderStatus.sent => sent,
    ReminderStatus.delivered => delivered,
    ReminderStatus.failed => failed,
    ReminderStatus.cancelled => null,
  };

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    waiting => l10n.smsStatusWaiting,
    sent => l10n.smsStatusSent,
    delivered => l10n.smsStatusDelivered,
    failed => l10n.smsStatusFailed,
  };
}
