import 'dart:async';

import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// The SDK's own properties that may leave the phone with an analytics event:
/// no session or device id, locale, time zone, device maker or model.
const _allowedSdkProperties = {
  r'$app_name',
  r'$app_namespace',
  r'$app_version',
  r'$app_build',
  r'$os_name',
  r'$os_version',
  r'$device_type',
  r'$lib',
  r'$lib_version',
  r'$geoip_disable',
};

/// [AnalyticsService] on PostHog. The account id and the switch live here, not
/// in the SDK, which `PosthogReportingService` sets up: the SDK's own identity
/// and opt-out would reach error reports too. [filter] puts the id on each
/// event as it leaves.
final class PosthogAnalyticsService() implements AnalyticsService {
  String? _userId;
  bool _enabled = false;

  bool get _isOff => _userId == null || !_enabled;

  /// The `beforeSend` of every event but `$exception`.
  PostHogEvent? filter(PostHogEvent event) {
    if (_isOff) return null;
    final properties = event.properties ?? const <String, Object>{};
    return event
      ..distinctId = _userId
      // A person profile, so that deleting the person deletes the events too.
      ..options = {'process_person_profile': true}
      ..properties = {
        for (final MapEntry(:key, :value) in properties.entries)
          // The caller's own keys are the ones without a `$`. The SDK also
          // stamps the last screen's name on later events; only a screen's
          // own event keeps it.
          if (!key.startsWith(r'$') ||
              _allowedSdkProperties.contains(key) ||
              (key == r'$screen_name' && event.event == r'$screen'))
            key: value,
      }
      ..userProperties = null
      ..userPropertiesSetOnce = null;
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> capture(String event, {Map<String, Object?> properties = const {}}) => _send(
    () => Posthog().capture(
      eventName: event,
      properties: {for (final MapEntry(:key, :value) in properties.entries) key: ?value},
    ),
  );

  @override
  Future<void> screen(String name) => _send(() => Posthog().screen(screenName: name));

  /// [properties] are not kept: an event carries no user properties.
  @override
  Future<void> identify(String userId, {Map<String, Object?> properties = const {}}) async =>
      _userId = userId;

  @override
  Future<void> reset() async {
    _userId = null;
    _enabled = false;
  }

  /// Switching off asks the SDK to send what it still holds, so that it arrives
  /// before an account deletion erases it. Not awaited, and no guarantee.
  @override
  Future<void> setEnabled({required bool enabled}) async {
    if (_enabled && !enabled) unawaited(guardPosthogCall('analytics flush', Posthog().flush));
    _enabled = enabled;
  }

  Future<void> _send(Future<void> Function() call) =>
      _isOff ? Future.value() : guardPosthogCall('analytics event', call);
}
