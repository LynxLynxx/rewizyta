import 'dart:async';

import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

/// The switch and the account id as the real adapter keeps them.
final class FakeAnalyticsService() implements AnalyticsService {
  String? userId;
  bool enabled = false;
  final calls = <String>[];

  bool get sends => enabled && userId != null;

  @override
  Future<void> identify(String userId, {Map<String, Object?> properties = const {}}) async {
    this.userId = userId;
    calls.add('identify $userId');
  }

  @override
  Future<void> setEnabled({required bool enabled}) async {
    this.enabled = enabled;
    calls.add('setEnabled $enabled');
  }

  @override
  Future<void> reset() async {
    userId = null;
    enabled = false;
    calls.add('reset');
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> capture(String event, {Map<String, Object?> properties = const {}}) async {}

  @override
  Future<void> screen(String name) async {}
}

void main() {
  late AppDatabase db;
  late AppSettingsRepository settings;
  late UserSessionObserver session;
  late FakeAnalyticsService analytics;
  late AnalyticsConsentService service;

  AnalyticsConsentService build({bool available = true, AppSettingsRepository? repository}) =>
      AnalyticsConsentServiceImpl(
        analytics,
        repository ?? settings,
        TransactionRunnerImpl(db),
        session,
        available: available,
      );

  Future<void> signIn(String? userId) async {
    session.session = userId == null ? null : UserSession(userId: userId);
    await pumpEventQueue();
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    settings = AppSettingsRepositoryImpl(db);
    session = UserSessionObserverImpl();
    analytics = FakeAnalyticsService();
    service = build()..init();
  });

  tearDown(() async {
    await service.dispose();
    await session.dispose();
    await db.close();
  });

  test('S189: agree, withdraw and agree again switch analytics on, off and on', () async {
    final values = <AnalyticsConsent>[];
    final subscription = service.watch().listen(values.add);
    await signIn('u1');
    expect(service.consent, AnalyticsConsent.undecided);
    expect(analytics.sends, isFalse);

    await service.setGranted(granted: true);
    expect(analytics.sends, isTrue);
    expect(analytics.userId, 'u1');
    expect(
      analytics.calls.indexOf('identify u1'),
      lessThan(analytics.calls.indexOf('setEnabled true')),
    );

    final withdrawal = service.setGranted(granted: false);
    expect(analytics.sends, isFalse, reason: 'off before the write');
    await withdrawal;
    expect(service.consent, AnalyticsConsent.refused);

    await service.setGranted(granted: true);
    await pumpEventQueue();
    expect(analytics.sends, isTrue);
    expect(values, [
      AnalyticsConsent.unavailable,
      AnalyticsConsent.undecided,
      AnalyticsConsent.granted,
      AnalyticsConsent.refused,
      AnalyticsConsent.granted,
    ]);
    await subscription.cancel();
  });

  test('S189: answers given without waiting are stored in their order', () async {
    await signIn('u1');

    await Future.wait([
      service.setGranted(granted: false),
      service.setGranted(granted: true),
    ]);

    expect(await settings.read(AppSettingKey.analyticsConsent), 'granted:u1');
    expect(service.consent, AnalyticsConsent.granted);
    expect(analytics.sends, isTrue);
  });

  test('S190: a sign-out stops analytics, and another account starts undecided', () async {
    await signIn('u1');
    await service.setGranted(granted: true);

    await signIn(null);
    expect(service.consent, AnalyticsConsent.unavailable);
    expect(analytics.sends, isFalse);
    expect(analytics.userId, isNull);
    expect(analytics.calls, contains('reset'));

    // The first account's rows are still there.
    await signIn('u2');
    expect(await settings.read(AppSettingKey.analyticsConsent), 'granted:u1');
    expect(service.consent, AnalyticsConsent.undecided);
    expect(analytics.sends, isFalse);
  });

  test('S190: a change of account without a sign-out stops analytics', () async {
    await signIn('u1');
    await service.setGranted(granted: true);

    await signIn('u2');

    expect(service.consent, AnalyticsConsent.undecided);
    expect(analytics.sends, isFalse);
  });

  test("S190: a late read of one account's answer never switches on for the next", () async {
    await service.dispose();
    final repository = MockAppSettingsRepository();
    final reads = <Completer<String?>>[];
    when(() => repository.read(AppSettingKey.analyticsConsent)).thenAnswer((_) {
      reads.add(Completer());
      return reads.last.future;
    });
    service = build(repository: repository)..init();
    await signIn('u1');
    await signIn('u2');

    reads.first.complete('granted:u1');
    await pumpEventQueue();

    expect(analytics.sends, isFalse);
    expect(analytics.calls, isNot(contains('identify u1')));
  });

  test('S189: a read still running never undoes a withdrawal', () async {
    await service.dispose();
    final repository = MockAppSettingsRepository();
    final read = Completer<String?>();
    when(() => repository.read(AppSettingKey.analyticsConsent)).thenAnswer((_) => read.future);
    when(() => repository.write(AppSettingKey.analyticsConsent, any())).thenAnswer((_) async {});
    service = build(repository: repository)..init();
    await signIn('u1');
    await service.setGranted(granted: false);

    read.complete('granted:u1');
    await pumpEventQueue();

    expect(service.consent, AnalyticsConsent.refused);
    expect(analytics.calls, isNot(contains('setEnabled true')));
  });

  test('S190: an answer given as the session changes is not stored', () async {
    await signIn('u1');

    final answer = service.setGranted(granted: true);
    session.session = const UserSession(userId: 'u2');
    await answer;
    await pumpEventQueue();

    expect(await settings.read(AppSettingKey.analyticsConsent), isNull);
    expect(analytics.sends, isFalse);
    expect(service.consent, AnalyticsConsent.undecided);
  });

  for (final (change, next) in [('sign-out', null), ('switch of account', 'u2')]) {
    test('S190: a withdrawal followed by a $change before its write is kept', () async {
      await signIn('u1');
      await service.setGranted(granted: true);

      final withdrawal = service.setGranted(granted: false);
      session.session = next == null ? null : UserSession(userId: next);
      await withdrawal;
      await pumpEventQueue();

      expect(await settings.read(AppSettingKey.analyticsConsent), 'refused:u1');
      await signIn('u1');
      expect(service.consent, AnalyticsConsent.refused);
      expect(analytics.sends, isFalse);
    });
  }

  for (final stored in [null, 'granted:u2']) {
    test('S190: a late withdrawal leaves a stored "$stored" as it is', () async {
      await signIn('u1');
      if (stored != null) await settings.write(AppSettingKey.analyticsConsent, stored);

      final withdrawal = service.setGranted(granted: false);
      session.session = null;
      await withdrawal;

      expect(await settings.read(AppSettingKey.analyticsConsent), stored);
    });
  }

  test('S189: a withdrawal whose write fails still switches off and throws', () async {
    await service.dispose();
    final repository = MockAppSettingsRepository();
    when(
      () => repository.read(AppSettingKey.analyticsConsent),
    ).thenAnswer((_) async => 'granted:u1');
    when(
      () => repository.write(AppSettingKey.analyticsConsent, any()),
    ).thenThrow(Exception('disk full'));
    service = build(repository: repository)..init();
    await signIn('u1');
    expect(analytics.sends, isTrue);

    await expectLater(service.setGranted(granted: false), throwsException);

    expect(analytics.sends, isFalse);
  });

  test('S191: the answer survives a restart, and a wipe removes it', () async {
    await signIn('u1');
    await service.setGranted(granted: true);
    await service.dispose();
    analytics = FakeAnalyticsService();

    service = build()..init();
    await pumpEventQueue();
    expect(service.consent, AnalyticsConsent.granted);
    expect(analytics.sends, isTrue);

    await SyncRepositoryImpl(db).wipe();
    expect(await settings.read(AppSettingKey.analyticsConsent), isNull);
  });

  test('S192: without a key the consent is unavailable and nothing is stored', () async {
    await service.dispose();
    analytics = FakeAnalyticsService();
    service = build(available: false)..init();
    await signIn('u1');

    await service.setGranted(granted: true);

    expect(service.consent, AnalyticsConsent.unavailable);
    expect(await settings.read(AppSettingKey.analyticsConsent), isNull);
    expect(analytics.calls, isEmpty);
  });
}
