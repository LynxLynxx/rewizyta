import 'dart:async';

import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

class MockRemindersService() extends Mock implements RemindersService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockSyncOwnerService() extends Mock implements SyncOwnerService;

Reminder reminder(ReminderStatus status) => Reminder(
  id: status.name,
  clientId: 'c',
  kind: ReminderKind.due,
  sendAt: DateTime.utc(2026, 10),
  status: status,
  phone: '+48601234567',
  body: 'x',
  createdAt: DateTime.utc(2026, 10),
  updatedAt: DateTime.utc(2026, 10),
);

void main() {
  late AppDatabase db;
  late UserSessionObserver session;
  late FakeAnalyticsService analytics;
  late AnalyticsConsentService consent;
  late MockRemindersService reminders;
  late SyncStateRepository syncState;
  late SyncOwnerService owner;
  late DateTime now;
  late UsageService service;

  Future<void> signIn(String? userId) async {
    session.session = userId == null ? null : UserSession(userId: userId);
    await pumpEventQueue();
  }

  Future<void> agree({bool granted = true}) async {
    await consent.setGranted(granted: granted);
    await pumpEventQueue();
  }

  Future<void> reopen() async {
    service.appOpened();
    await pumpEventQueue();
  }

  void remindersAre(List<Reminder> rows) =>
      when(() => reminders.watchAll()).thenAnswer((_) => Stream.value(rows));

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    session = UserSessionObserverImpl();
    analytics = FakeAnalyticsService();
    consent = AnalyticsConsentServiceImpl(
      analytics,
      AppSettingsRepositoryImpl(db),
      TransactionRunnerImpl(db),
      session,
      available: true,
    )..init();
    reminders = MockRemindersService();
    remindersAre(const []);
    syncState = SyncStateRepositoryImpl(db);
    owner = SyncOwnerServiceImpl(syncState);
    now = DateTime(2026, 12, 31, 9);
    service = UsageServiceImpl(analytics, consent, reminders, owner, session, now: () => now)
      ..init();
  });

  tearDown(() async {
    await service.dispose();
    await consent.dispose();
    await session.dispose();
    await db.close();
  });

  group('app_opened', () {
    test('S355: consent there at start gives one event', () async {
      await signIn('u1');
      await agree();
      await service.dispose();
      await signIn(null);
      analytics.events.clear();
      await signIn('u1');

      service = UsageServiceImpl(analytics, consent, reminders, owner, session, now: () => now)
        ..init();
      await pumpEventQueue();

      expect(analytics.names, ['app_opened']);
      expect(analytics.events.single.userId, 'u1');
    });

    test('S355: consent given later sends it then', () async {
      await signIn('u1');
      await reopen();
      expect(analytics.events, isEmpty);

      await agree();

      expect(analytics.names, ['app_opened']);
    });

    test('S355: consent never given sends none', () async {
      await reopen();
      await signIn('u1');
      await reopen();
      await agree(granted: false);
      await reopen();

      expect(analytics.events, isEmpty);
    });

    test('S355: two returns on one day give one event, the next day another', () async {
      await signIn('u1');
      await agree();
      now = DateTime(2026, 12, 31, 23, 59);
      await reopen();
      await reopen();
      expect(analytics.events, hasLength(1));

      now = DateTime(2027, 1, 1, 0, 1);
      await reopen();

      expect(analytics.events, hasLength(2));
    });

    test('S355: another account on the same day gets its own event', () async {
      await signIn('u1');
      await agree();
      await signIn(null);
      await signIn('u2');
      await reopen();
      expect([for (final event in analytics.events) event.userId], ['u1']);

      await agree();

      expect([for (final event in analytics.events) event.userId], ['u1', 'u2']);
    });

    for (final MapEntry(key: how, value: capture) in analyticsFailures.entries) {
      test('S354: nothing escapes when capture $how', () async {
        analytics.onCapture = capture;
        await signIn('u1');
        await agree();
        await reopen();

        expect(analytics.names, ['app_opened']);
      });
    }
  });

  group('reminder_sent', () {
    for (final (name, statuses, sent) in [
      ('no reminder', <ReminderStatus>[], false),
      ('only a pending one', [ReminderStatus.pending], false),
      ('a sent one', [ReminderStatus.pending, ReminderStatus.sent], true),
      ('a delivered one', [ReminderStatus.delivered], true),
    ]) {
      test('S356: with $name it is $sent', () async {
        remindersAre([for (final status in statuses) reminder(status)]);
        await signIn('u1');
        await agree();

        expect(analytics.events.single.properties, {'reminder_sent': sent});
      });
    }

    for (final (name, rowsOwner, properties) in [
      ('another account', 'u2', <String, Object?>{}),
      ('the same account', 'u1', <String, Object?>{'reminder_sent': true}),
    ]) {
      test('S356: with rows of $name the properties are $properties', () async {
        await syncState.write(SyncStateKey.userId, rowsOwner);
        remindersAre([reminder(ReminderStatus.sent)]);
        await signIn('u1');
        await agree();

        expect(analytics.names, ['app_opened']);
        expect(analytics.events.single.properties, properties);
      });
    }

    test('S356: a failed read sends the event without the property', () async {
      when(
        () => reminders.watchAll(),
      ).thenAnswer((_) => Stream.error(StateError('database is locked')));
      await signIn('u1');
      await agree();

      expect(analytics.names, ['app_opened']);
      expect(analytics.events.single.properties, isEmpty);
    });

    test('S356: a failed owner read sends the event without the property', () async {
      final broken = MockSyncOwnerService();
      when(broken.read).thenThrow(StateError('database is locked'));
      owner = broken;
      await service.dispose();
      service = UsageServiceImpl(analytics, consent, reminders, owner, session, now: () => now)
        ..init();
      await signIn('u1');
      await agree();

      expect(analytics.names, ['app_opened']);
      expect(analytics.events.single.properties, isEmpty);
    });

    /// Holds the read open; completing it lets every waiting attempt go on.
    Completer<List<Reminder>> gate() {
      final read = Completer<List<Reminder>>();
      when(() => reminders.watchAll()).thenAnswer((_) => Stream.fromFuture(read.future));
      return read;
    }

    test('S356: a consent withdrawn during the read drops the event', () async {
      final read = gate();
      await signIn('u1');
      await agree();
      await agree(granted: false);

      read.complete(const []);
      await pumpEventQueue();

      expect(analytics.events, isEmpty);
    });

    test('S356: withdrawn and given again during the read gives one event', () async {
      final read = gate();
      await signIn('u1');
      await agree();
      await agree(granted: false);
      await agree();

      read.complete(const []);
      await pumpEventQueue();

      expect(analytics.events, hasLength(1));
    });

    test('S356: an account change during the read drops the old event', () async {
      final read = gate();
      await signIn('u1');
      await agree();
      await signIn(null);
      await signIn('u2');
      await agree();

      read.complete(const []);
      await pumpEventQueue();

      expect([for (final event in analytics.events) event.userId], ['u2']);
    });

    test('S356: a session that changed before the consent did drops the event', () async {
      final stale = MockAnalyticsConsentService();
      when(stale.watch).thenAnswer((_) => const Stream.empty());
      when(() => stale.consent).thenReturn(AnalyticsConsent.granted);
      final read = gate();
      await service.dispose();
      await signIn('u1');
      analytics.grant();
      service = UsageServiceImpl(analytics, stale, reminders, owner, session, now: () => now)
        ..init();
      await reopen();

      await signIn(null);
      // The real consent service reset the fake; only the session check is left.
      analytics.grant();
      read.complete(const []);
      await pumpEventQueue();

      expect(analytics.events, isEmpty);
    });
  });
}
