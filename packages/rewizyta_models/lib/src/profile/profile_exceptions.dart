/// Thrown when the account's profile is not on the phone: nobody is signed in
/// or the first pull has not brought it. The app never creates one; the
/// server does at sign-up.
final class const ProfileNotFoundException() implements Exception {
  @override
  String toString() => 'ProfileNotFoundException()';
}

/// Thrown when the settings cannot be saved because of one field.
final class const ProfileValidationException(final ProfileValidationError error)
    implements Exception {
  @override
  String toString() => 'ProfileValidationException($error)';
}

/// Field-level validation outcomes. Localized in the view-model layer.
enum ProfileValidationError() {
  /// A phone that is not a number (E.164 once normalised). Blank is allowed.
  phoneInvalid,

  /// The SMS template is empty or longer than `Profile.maxTemplateLength`.
  templateInvalid,

  /// No offsets, or one outside 1 to `Profile.maxOffsetDays`.
  offsetsInvalid,

  /// Not `HH:MM`, or the day does not end after it starts.
  hoursInvalid,

  /// Not a whole number from 1 to `Profile.maxSlotsPerDay`.
  slotsPerDayInvalid,

  /// Not a whole number of minutes from 5 to `Profile.maxSlotMinutes`.
  slotMinutesInvalid,

  /// Not a whole number from 5 to `Profile.maxTravelSpeedKmh`.
  travelSpeedInvalid,

  /// The geocoder found no place in Poland for the home address.
  homeNotFound,

  /// A home address was typed but never located, so saving would drop it.
  /// The form's verdict, not the service's: the service never sees the text.
  homePending,
}
