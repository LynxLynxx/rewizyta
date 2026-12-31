/// What the phone allows the caller card to do.
enum CallerCardAccess() {
  /// The phone cannot show the card: not Android, Android 10 or older, or no call-screening role.
  unsupported,

  /// The app does not have the role.
  off,

  /// It has the role but may not read the contacts.
  withoutContacts,
  on,
}

/// The call-screening role behind a vendor-agnostic interface.
abstract interface class CallerCardRoleService() {
  /// What the phone allows now. Asks for nothing.
  Future<CallerCardAccess> access();

  /// Android's dialog for the call-screening role, unless the app has it. Returns the access after it.
  Future<CallerCardAccess> request();

  /// The phone's screen with the default apps.
  Future<void> openSettings();
}
