import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// What leaves the phone: errors, with their type, stack trace, reason and the app's own log
/// lines, never an error's message text, a screen, a recording or a user; and what [filter],
/// analytics' own, lets through. Without a filter, errors only.
void configurePosthog(PostHogConfig config, {BeforeSendCallback? filter}) {
  config
    ..captureApplicationLifecycleEvents = false
    ..preloadFeatureFlags = false
    ..sendFeatureFlagEvent = false
    ..sessionReplay = false
    ..surveys = false
    ..capturePushNotificationSubscriptions = false
    ..capturePushNotificationOpened = false
    ..personProfiles = PostHogPersonProfiles.never
    ..disableGeoIp = true
    // One callback: the SDK ends a list at the first null.
    ..beforeSend = [
      (event) => event.event == r'$exception' ? _scrub(event) : filter?.call(event),
    ];
  config.rageClickConfig.enabled = false;
  // The app's own handlers call recordError; a native report would be sent
  // past beforeSend.
  config.errorTrackingConfig
    ..captureFlutterErrors = false
    ..captureSilentFlutterErrors = false
    ..capturePlatformDispatcherErrors = false
    ..captureNativeExceptions = false
    ..captureNativeCrashes = false
    ..captureIsolateErrors = false;
}

/// The prefix of [ReportingService.setCustomKey]'s properties, which lets
/// beforeSend tell them from what the SDK adds.
const _customPrefix = 'custom_';

/// The properties of an `$exception` event that may leave the phone. Everything
/// else the SDKs add (locale, time zone, carrier, screen, user agent) stays.
const _allowedProperties = {
  r'$exception_level',
  'reason',
  'fatal',
  r'$app_name',
  r'$app_namespace',
  r'$app_version',
  r'$app_build',
  r'$os_name',
  r'$os_version',
  r'$device_manufacturer',
  r'$device_model',
  r'$device_type',
  r'$lib',
  r'$lib_version',
  r'$geoip_disable',
};

/// Throwing here drops the event, which the SDK does for us.
PostHogEvent? _scrub(PostHogEvent event) {
  if (event.event != r'$exception') return null;
  final properties = event.properties ?? const <String, Object>{};
  return event
    ..properties = {
      for (final MapEntry(:key, :value) in properties.entries)
        if (_allowedProperties.contains(key) || key.startsWith(_customPrefix)) key: value,
      r'$exception_list': [
        for (final exception in _maps(properties[r'$exception_list'])) _scrubException(exception),
      ],
      // The app's log lines; a step's other properties are not ours.
      r'$exception_steps': [
        for (final step in _maps(properties[r'$exception_steps']))
          _only(step, const {r'$message', r'$timestamp'}),
      ],
      // Where a release build's addresses are looked up in its symbols.
      r'$debug_images': [
        for (final image in _maps(properties[r'$debug_images']))
          _only(image, const {'debug_id', 'image_addr', 'type'}),
      ],
    }
    ..userProperties = null
    ..userPropertiesSetOnce = null
    ..options = {'process_person_profile': false};
}

Iterable<Map<Object?, Object?>> _maps(Object? list) =>
    list is List ? list.whereType<Map<Object?, Object?>>() : const [];

Map<String, Object> _only(Object? map, Set<String> keys) => {
  if (map is Map)
    for (final key in keys)
      if (map[key] case final Object value) key: value,
};

/// Without `value`, the message text: the one of the error and of each cause.
Map<String, Object> _scrubException(Map<Object?, Object?> exception) {
  final stackTrace = exception['stacktrace'];
  return {
    ..._only(exception, const {'type', 'module', 'thread_id'}),
    'mechanism': _only(exception['mechanism'], const {'type', 'handled', 'synthetic'}),
    if (stackTrace is Map)
      'stacktrace': {
        ..._only(stackTrace, const {'type'}),
        'frames': [
          for (final frame in _maps(stackTrace['frames']))
            // A line of a trace that is not a frame arrives whole, as the
            // "function" of an unparsed one, and can be a message.
            if (frame['filename'] != 'unparsed')
              _only(frame, const {
                'platform',
                'lang',
                'abs_path',
                'in_app',
                'synthetic',
                'package',
                'function',
                'filename',
                'lineno',
                'colno',
                'chunk_id',
                'instruction_addr',
                'image_addr',
              }),
        ],
      },
  };
}

/// Runs an SDK call in its own error zone: the SDK can also let a failed platform
/// call escape as an unhandled error, which the app's handler would report, fail
/// on and get back, without end. [what] names the lost data in the debug line.
Future<void> guardPosthogCall(String what, Future<void> Function() call) {
  final done = Completer<void>();
  void failed(Object error) => debugPrint('$what not sent: ${error.runtimeType}');
  runZonedGuarded(() async {
    try {
      await call();
    } on Object catch (error) {
      failed(error);
    } finally {
      done.complete();
    }
  }, (error, _) => failed(error));
  return done.future;
}

/// [ReportingService] on PostHog error tracking, and the one place the SDK is set
/// up. What a report holds is decided by [configurePosthog]; [filter] is what
/// lets analytics events through.
final class PosthogReportingService({
  required final String apiKey,
  required final String host,
  final BeforeSendCallback? filter,
}) implements ReportingService {
  final _customKeys = <String, Object>{};
  bool _started = false;
  bool _enabled = true;

  @override
  Future<void> init() async {
    try {
      final config = PostHogConfig(apiKey)..host = host;
      configurePosthog(config, filter: filter);
      await Posthog().setup(config);
      _started = true;
    } on Object catch (error) {
      // No error reports then; the app starts all the same.
      debugPrint('error reporting did not start: ${error.runtimeType}');
    }
  }

  @override
  Future<void> recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal = false,
  }) => _send(
    () => Posthog().captureException(
      error: error,
      stackTrace: stackTrace,
      properties: {..._customKeys, 'reason': ?reason, 'fatal': fatal},
      options: {'process_person_profile': false},
    ),
  );

  @override
  void log(String message) => _send(() => Posthog().addExceptionStep(message));

  /// Does nothing: a report is never tied to an account, agreed to analytics or
  /// not. So the SDK's identify and reset are never called; analytics sets the
  /// account id on its own events in `beforeSend`.
  @override
  void setUserIdentifier(String? id) {}

  @override
  void setCustomKey(String key, Object value) => _customKeys['$_customPrefix$key'] = value;

  /// Never the SDK's opt-out, here or for analytics consent: it is one switch for
  /// both, and error reports go out without consent. A report already queued on
  /// the phone still goes out.
  @override
  Future<void> setEnabled({required bool enabled}) async => _enabled = enabled;

  Future<void> _send(Future<void> Function() call) =>
      !_started || !_enabled ? Future.value() : guardPosthogCall('error report', call);
}
