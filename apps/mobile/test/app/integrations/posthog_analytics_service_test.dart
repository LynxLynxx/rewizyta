import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:rewizyta/app/integrations/posthog_analytics_service.dart';
import 'package:rewizyta/app/integrations/posthog_reporting_service.dart';

const _userId = '6a1f0c2e-account';

/// What the SDK adds on the platform side before the Dart beforeSend sees an
/// event.
const _sdkProperties = <String, Object>{
  r'$app_name': 'Rewizyta',
  r'$app_namespace': 'app.id',
  r'$app_version': '0.1.0',
  r'$app_build': '1',
  r'$os_name': 'Android',
  r'$os_version': '16',
  r'$device_type': 'Mobile',
  r'$lib': 'posthog-flutter',
  r'$lib_version': '6.7.1',
  r'$geoip_disable': true,
  r'$session_id': 'session-1',
  r'$device_id': 'device-1',
  r'$locale': 'pl-PL',
  r'$timezone': 'Europe/Warsaw',
  r'$device_model': 'Pixel',
  r'$device_manufacturer': 'Google',
  r'$is_identified': false,
  r'$process_person_profile': false,
  r'$set': {'name': 'x'},
};

const _allowed = {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('posthog_flutter');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  Future<Object?> platform(MethodCall call) async {
    calls.add(call);
    if (call.method != 'buildEvent') return null;
    final arguments = (call.arguments as Map).cast<String, Object?>();
    return {
      'event': arguments['eventName'],
      'uuid': 'event-1',
      'distinctId': 'installation-1',
      'timestamp': 1,
      'properties': {..._sdkProperties, ...(arguments['properties']! as Map)},
      'options': arguments['options'],
    };
  }

  List<Map<Object?, Object?>> sent() => [
    for (final call in calls)
      if (call.method == 'sendBuiltEvent') call.arguments as Map,
  ];

  late PosthogAnalyticsService analytics;

  setUp(() async {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, platform);
    analytics = PosthogAnalyticsService();
    await PosthogReportingService(
      apiKey: 'phc_test',
      host: 'https://reports.invalid',
      filter: analytics.filter,
    ).init();
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, platform);
    await Posthog().close();
    messenger.setMockMethodCallHandler(channel, null);
  });

  Future<void> agree() async {
    await analytics.identify(_userId);
    await analytics.setEnabled(enabled: true);
  }

  PostHogEvent event(String name) => PostHogEvent(
    event: name,
    distinctId: 'installation-1',
    properties: {..._sdkProperties, 'count': 2},
    userProperties: {'name': 'x'},
    userPropertiesSetOnce: {'name': 'x'},
  );

  PostHogEvent? beforeSend(PostHogEvent event) {
    final config = PostHogConfig('phc_test');
    configurePosthog(config, filter: analytics.filter);
    return config.beforeSend.single(event);
  }

  test('S186: an event is dropped without an account, while off and without a filter', () async {
    expect(beforeSend(event('client_added')), isNull);
    await analytics.setEnabled(enabled: true);
    expect(beforeSend(event('client_added')), isNull, reason: 'no account');

    await analytics.setEnabled(enabled: false);
    await analytics.identify(_userId);
    expect(beforeSend(event('client_added')), isNull, reason: 'off');

    await analytics.setEnabled(enabled: true);
    final config = PostHogConfig('phc_test');
    configurePosthog(config);
    expect(config.beforeSend.single(event('client_added')), isNull, reason: 'no filter');
  });

  test('S187: with consent an event has the account id, the option and allowed keys', () async {
    await agree();

    await analytics.capture('client_added', properties: {'count': 2, 'note': null});

    final sentEvent = sent().single;
    expect(sentEvent['event'], 'client_added');
    expect(sentEvent['distinctId'], _userId);
    expect(sentEvent['options'], {'process_person_profile': true});
    expect(sentEvent['userProperties'], isNull);
    expect(sentEvent['userPropertiesSetOnce'], isNull);
    final properties = sentEvent['properties']! as Map;
    expect(properties.keys.toSet(), {..._allowed, 'count'});
    // Nothing else of the event names the installation or the phone, under any key.
    final whole = jsonEncode(sentEvent, toEncodable: (value) => '$value');
    for (final value in ['installation-1', 'session-1', 'device-1', 'pl-PL', 'Europe/Warsaw']) {
      expect(whole, isNot(contains(value)));
    }
    expect(
      calls.map((call) => call.method),
      isNot(anyOf(contains('identify'), contains('reset'), contains('disable'))),
    );
  });

  test('S187: a screen keeps its name, and a later event does not carry it', () async {
    await agree();

    await analytics.screen('today');
    await analytics.capture('client_added', properties: {'count': 1});

    final [screen, capture] = sent();
    expect(screen['event'], r'$screen');
    expect(screen['properties'], containsPair(r'$screen_name', 'today'));
    expect((capture['properties']! as Map).keys, isNot(contains(r'$screen_name')));
  });

  test('S188: an error report is the same before, with and after consent', () async {
    String report() {
      // A fresh one each time: the scrub changes the event it is given.
      final result = beforeSend(
        PostHogEvent(
          event: r'$exception',
          distinctId: 'installation-1',
          properties: {..._sdkProperties, 'reason': 'sync'},
        ),
      )!;
      return jsonEncode({
        'distinctId': result.distinctId,
        'properties': result.properties,
        'options': result.options,
        'userProperties': result.userProperties,
        'userPropertiesSetOnce': result.userPropertiesSetOnce,
      });
    }

    final before = report();
    await agree();
    final granted = report();
    await analytics.setEnabled(enabled: false);
    final withdrawn = report();

    expect(granted, before);
    expect(withdrawn, before);
    expect(before, contains('installation-1'));
    expect(before, isNot(contains(_userId)));
  });

  test('S189: agreeing, withdrawing and agreeing again pass, stop and pass events', () async {
    await agree();
    await analytics.capture('one');
    await analytics.setEnabled(enabled: false);
    calls.clear();
    await analytics.capture('two');
    await analytics.screen('two');
    expect(calls, isEmpty);
    expect(beforeSend(event('two')), isNull);

    await analytics.setEnabled(enabled: true);
    await analytics.capture('three');
    expect([for (final e in sent()) e['event']], ['three']);
  });

  test('S190: reset clears the account and the switch', () async {
    await agree();

    await analytics.reset();
    await analytics.setEnabled(enabled: true);

    expect(beforeSend(event('client_added')), isNull);
  });

  test('S193: a failing SDK call reaches neither the caller nor the error reports', () async {
    await agree();
    final leaked = <Object>[];
    final handlers = <Future<Object?> Function(MethodCall)?>[
      // At once: an error of the platform, and no platform at all.
      (_) => throw StateError('no SDK'),
      null,
      // Later.
      (_) => Future.delayed(const Duration(milliseconds: 10), () => throw StateError('late')),
    ];

    await runZonedGuarded(() async {
      for (final handler in handlers) {
        messenger.setMockMethodCallHandler(channel, handler);
        await analytics.capture('client_added');
        await analytics.screen('today');
      }
      await pumpEventQueue();
    }, (error, _) => leaked.add(error));

    expect(leaked, isEmpty);
  });

  test('switching off flushes the queue once and never waits for it', () async {
    final handlers = <Future<Object?> Function(MethodCall)>[
      platform,
      (call) {
        calls.add(call);
        return Completer<Object?>().future;
      },
      (call) {
        calls.add(call);
        throw StateError('offline');
      },
    ];
    for (final handler in handlers) {
      await agree();
      calls.clear();
      messenger.setMockMethodCallHandler(channel, handler);

      await analytics.setEnabled(enabled: false);
      await analytics.setEnabled(enabled: false);
      await pumpEventQueue();

      expect([for (final call in calls) call.method], ['flush']);
    }
  });
}
