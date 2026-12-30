/// Keys of the local `app_settings` table, stored in snake_case. Device
/// preferences survive another account signing in; the keys in
/// [accountScoped] go with the account's data (`SyncRepository.wipe`).
enum AppSettingKey() {
  onboardingDone,
  themeMode,
  contactsImportDone,
  analyticsConsent;

  /// The account's progress, not the device's: a new key that belongs to
  /// the account goes here.
  static const accountScoped = [onboardingDone, contactsImportDone, analyticsConsent];
}

/// Preferences of this phone. Local only: never synced, so a new phone starts
/// with the defaults.
abstract interface class AppSettingsRepository() {
  Future<String?> read(AppSettingKey key);

  /// The value now and after every change; null while the key is unset.
  Stream<String?> watch(AppSettingKey key);

  /// Stores [value], or removes the key when it is null.
  Future<void> write(AppSettingKey key, String? value);
}
