import 'package:flutter/widgets.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// Inline field errors are state, not events: the enum lives in the domain,
/// the wording here.
extension ProfileValidationErrorX on ProfileValidationError {
  String localizedMessage(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      ProfileValidationError.phoneInvalid => l10n.validationPhoneInvalid,
      ProfileValidationError.templateInvalid => l10n.validationTemplateInvalid(
        Profile.maxTemplateLength,
      ),
      ProfileValidationError.offsetsInvalid => l10n.validationOffsetsInvalid,
      ProfileValidationError.hoursInvalid => l10n.validationHoursInvalid,
      ProfileValidationError.slotsPerDayInvalid => l10n.validationSlotsPerDayInvalid(
        Profile.maxSlotsPerDay,
      ),
      ProfileValidationError.slotMinutesInvalid => l10n.validationSlotMinutesInvalid(
        Profile.maxSlotMinutes,
      ),
      ProfileValidationError.travelSpeedInvalid => l10n.validationTravelSpeedInvalid(
        Profile.maxTravelSpeedKmh,
      ),
      ProfileValidationError.homeNotFound => l10n.validationHomeNotFound,
      ProfileValidationError.homePending => l10n.validationHomePending,
    };
  }
}
