import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';

const _name = 'Jan Kowalski';
const _phone = '+48 601 234 567';
const _text = 'no visit for $_name, $_phone';

/// An error that carries its text to the report's cause chain.
class CausedException(final Object cause) implements Exception {
  @override
  String toString() => _text;
}

void _expectNoPersonalData(Object? report) {
  final json = jsonEncode(report, toEncodable: (value) => '$value');
  expect(json, isNot(contains('Kowalski')));
  expect(json, isNot(contains('601 234 567')));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('posthog_flutter');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  /// The platform side: keeps the exception steps and adds what it adds to an
  /// event before the Dart beforeSend sees it.
  Future<Object?> platform(MethodCall call) async {
    calls.add(call);
    if (call.method != 'buildEvent') return null;
    final arguments = (call.arguments as Map).cast<String, Object?>();
    return {
      'event': arguments['eventName'],
      'uuid': 'event-1',
      'distinctId': 'installation-1',
      'timestamp': 1,
      'properties': {
        ...(arguments['properties']! as Map),
        r'$exception_steps': [
          for (final step in calls.where((call) => call.method == 'addExceptionStep'))
            {r'$message': (step.arguments as Map)['message'], r'$timestamp': '2026-12-29'},
        ],
        r'$os_version': '16',
        r'$app_version': '0.1.0',
        r'$device_name': _name,
        r'$network_carrier': _name,
        r'$screen_name': _name,
        r'$set': {'name': _name},
      },
      'options': arguments['options'],
    };
  }

  List<Map<Object?, Object?>> sent() => [
    for (final call in calls)
      if (call.method == 'sendBuiltEvent') call.arguments as Map,
  ];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, platform);
  });

  tearDown(() async {
    await Posthog().close();
    messenger.setMockMethodCallHandler(channel, null);
  });

  group(configurePosthog, () {
    late PostHogConfig config;

    setUp(() {
      config = PostHogConfig('phc_test');
      configurePosthog(config);
    });

    PostHogEvent? beforeSend(PostHogEvent event) => config.beforeSend.single(event);

    test('S53: beforeSend keeps types and stack traces, never a text', () {
      final event = PostHogEvent(
        event: r'$exception',
        properties: {
          'reason': 'sync',
          'client': _name,
          r'$exception_list': [
            for (final type in ['StateError', 'FormatException'])
              {
                'type': type,
                'value': _text,
                'mechanism': {'type': 'generic', 'handled': true, 'data': _text},
                'stacktrace': {
                  'type': 'raw',
                  'frames': [
                    {'platform': 'dart', 'function': 'save', 'filename': 'a.dart', 'vars': _name},
                    {'platform': 'dart', 'function': _text, 'filename': 'unparsed'},
                  ],
                },
              },
          ],
          r'$exception_steps': [
            {r'$message': 'sync refused', 'client': _name},
          ],
        },
        userProperties: {'name': _name},
        userPropertiesSetOnce: {'phone': _phone},
        options: {'product_tour_id': _name},
      );

      final report = beforeSend(event)!;

      _expectNoPersonalData([report.properties, report.options]);
      expect(report.userProperties, isNull);
      expect(report.userPropertiesSetOnce, isNull);
      expect(report.options, {'process_person_profile': false});
      expect(report.properties!['reason'], 'sync');
      expect(report.properties![r'$exception_steps'], [
        {r'$message': 'sync refused'},
      ]);
      final exceptions = report.properties![r'$exception_list']! as List;
      expect([for (final e in exceptions) (e as Map)['type']], ['StateError', 'FormatException']);
      for (final exception in exceptions) {
        final frames = ((exception as Map)['stacktrace'] as Map)['frames'] as List;
        expect(frames, [
          {'platform': 'dart', 'function': 'save', 'filename': 'a.dart'},
        ]);
      }
    });

    test('S54: a custom event and a screen event are dropped, and every switch is off', () {
      expect(beforeSend(PostHogEvent(event: 'client_added')), isNull);
      expect(beforeSend(PostHogEvent(event: r'$screen')), isNull);
      expect(
        {
          'captureApplicationLifecycleEvents': config.captureApplicationLifecycleEvents,
          'preloadFeatureFlags': config.preloadFeatureFlags,
          'sendFeatureFlagEvent': config.sendFeatureFlagEvent,
          'sessionReplay': config.sessionReplay,
          'surveys': config.surveys,
          'capturePushNotificationSubscriptions': config.capturePushNotificationSubscriptions,
          'capturePushNotificationOpened': config.capturePushNotificationOpened,
          'rageClick': config.rageClickConfig.enabled,
          'captureFlutterErrors': config.errorTrackingConfig.captureFlutterErrors,
          'captureSilentFlutterErrors': config.errorTrackingConfig.captureSilentFlutterErrors,
          'capturePlatformDispatcherErrors':
              config.errorTrackingConfig.capturePlatformDispatcherErrors,
          'captureNativeExceptions': config.errorTrackingConfig.captureNativeExceptions,
          'captureNativeCrashes': config.errorTrackingConfig.captureNativeCrashes,
          'captureIsolateErrors': config.errorTrackingConfig.captureIsolateErrors,
        }..removeWhere((_, on) => !on),
        isEmpty,
      );
      expect(config.personProfiles, PostHogPersonProfiles.never);
      expect(config.disableGeoIp, isTrue);
    });
  });

  // The real SDK over a mocked platform: what `sendBuiltEvent` gets is what
  // the native SDK queues.
  group(PosthogReportingService, () {
    late PosthogReportingService service;

    setUp(() async {
      service = PosthogReportingService(apiKey: 'phc_test', host: 'https://reports.invalid');
      await service.init();
    });

    test('sends the error with its causes, reason, lines and keys, without a text', () async {
      service
        ..log('sync refused')
        ..setCustomKey('screens', 3)
        ..setUserIdentifier('u1');

      await service.recordError(
        CausedException(PlatformException(code: _name, message: _text, details: _text)),
        StackTrace.current,
        reason: 'sync',
        fatal: true,
      );

      final event = sent().single;
      _expectNoPersonalData(event);
      expect(event['event'], r'$exception');
      expect(event['distinctId'], 'installation-1');
      expect(event['options'], {'process_person_profile': false});
      final properties = event['properties']! as Map;
      expect(properties, containsPair('reason', 'sync'));
      expect(properties, containsPair('fatal', true));
      expect(properties, containsPair('custom_screens', 3));
      expect(properties, containsPair(r'$os_version', '16'));
      expect(properties, containsPair(r'$app_version', '0.1.0'));
      expect(properties, containsPair(r'$geoip_disable', true));
      expect(jsonEncode(properties[r'$exception_steps']), contains('sync refused'));
      expect(
        [for (final e in properties[r'$exception_list'] as List) (e as Map)['type']],
        ['CausedException', 'PlatformException'],
      );
      expect(jsonEncode(properties), contains('posthog_reporting_service_test.dart'));
      expect(calls.map((call) => call.method), isNot(contains('identify')));
    });

    test('sends nothing while disabled', () async {
      await service.setEnabled(enabled: false);
      calls.clear();

      service.log('while off');
      await service.recordError(StateError(_text), StackTrace.current);

      expect(calls, isEmpty);

      await service.setEnabled(enabled: true);
      await service.recordError(StateError(_text), StackTrace.current);

      expect(sent(), hasLength(1));
    });

    // A missing handler is a MissingPluginException, which the SDK does not catch.
    test('init never throws, and a service that did not start sends nothing', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final broken = PosthogReportingService(apiKey: 'phc_test', host: 'https://reports.invalid');

      await expectLater(broken.init(), completes);
      messenger.setMockMethodCallHandler(channel, platform);
      calls.clear();
      await broken.recordError(StateError(_text), StackTrace.current);
      broken.log('a line');

      expect(calls, isEmpty);
    });

    test('a platform that stops answering leaks no error back to the app', () async {
      final leaked = <Object>[];
      await runZonedGuarded(() async {
        messenger.setMockMethodCallHandler(channel, (_) => throw StateError('no SDK'));
        await service.recordError(StateError(_text), StackTrace.current);
        service.log('a line');
        await pumpEventQueue();
      }, (error, _) => leaked.add(error));

      expect(leaked, isEmpty);
      // For the tearDown's close.
      messenger.setMockMethodCallHandler(channel, platform);
    });
  });
}
