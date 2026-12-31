import 'package:rewizyta_services/src/analytics/analytics_service.dart';

/// Fire and forget: what calls this never waits for analytics, and neither a
/// throw nor a failed future reaches it. Consent and the account are the
/// adapter's switch at the time of this call (`AnalyticsConsentService`).
void captureQuietly(
  AnalyticsService analytics,
  String event, {
  Map<String, Object?> properties = const {},
}) => Future.sync(() => analytics.capture(event, properties: properties)).ignore();
