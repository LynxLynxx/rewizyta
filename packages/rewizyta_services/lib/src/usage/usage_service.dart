/// Records that the app is in use. Only the app on the screen starts it, never a background task.
abstract interface class UsageService() {
  /// The app has started. Follows the consent from here on.
  void init();

  /// The app came back to the screen.
  void appOpened();

  Future<void> dispose();
}
