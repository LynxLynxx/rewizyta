/// The account's answer about analytics. [unavailable]: a build without a
/// PostHog key, nobody signed in, or the stored answer not read yet.
enum AnalyticsConsent() {
  unavailable,
  undecided,
  granted,
  refused,
}

/// Keeps the answer on the phone and switches `AnalyticsService` with it.
/// Error reports do not depend on it.
abstract interface class AnalyticsConsentService() {
  /// Starts following the session.
  void init();

  AnalyticsConsent get consent;

  /// The current value on subscribe, then every change.
  Stream<AnalyticsConsent> watch();

  /// Stores the signed-in account's answer; does nothing while unavailable.
  Future<void> setGranted({required bool granted});

  Future<void> dispose();
}
