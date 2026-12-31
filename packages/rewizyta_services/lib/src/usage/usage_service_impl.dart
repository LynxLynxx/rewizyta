import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/analytics/analytics_consent_service.dart';
import 'package:rewizyta_services/src/analytics/analytics_service.dart';
import 'package:rewizyta_services/src/analytics/capture_quietly.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';
import 'package:rewizyta_services/src/reminder/reminders_service.dart';
import 'package:rewizyta_services/src/sync/sync_owner_service.dart';
import 'package:rewizyta_services/src/usage/usage_service.dart';

final class UsageServiceImpl(
  final AnalyticsService _analytics,
  final AnalyticsConsentService _consent,
  final RemindersService _reminders,
  final SyncOwnerService _owner,
  final UserSessionObserver _session, {

  /// Local time: the day is the phone's calendar day.
  DateTime Function()? now,
}) implements UsageService {
  static const _appOpenedEvent = 'app_opened';
  static const _reminderSentKey = 'reminder_sent';

  final DateTime Function() _now = now ?? DateTime.now;
  StreamSubscription<AnalyticsConsent>? _subscription;

  /// The day of the last event, null when the next one is due.
  DateTime? _recordedDay;

  /// Grows when the consent stops being granted, so a read still running drops
  /// its event.
  int _generation = 0;

  @override
  void init() => _subscription ??= _consent.watch().listen(_onConsent);

  @override
  void appOpened() => unawaited(_record());

  @override
  Future<void> dispose() async {
    _generation++;
    await _subscription?.cancel();
  }

  void _onConsent(AnalyticsConsent consent) {
    if (consent == AnalyticsConsent.granted) {
      unawaited(_record());
    } else {
      _recordedDay = null;
      _generation++;
    }
  }

  Future<void> _record() async {
    final userId = _session.session?.userId;
    if (userId == null || _consent.consent != AnalyticsConsent.granted) return;
    final now = _now();
    final day = DateTime(now.year, now.month, now.day);
    if (day == _recordedDay) return;
    // Claimed before the read, so two returns at once record one event.
    _recordedDay = day;
    final generation = _generation;
    bool? reminderSent;
    try {
      // Local rows are not keyed by user: until the sync wipes them they can be
      // another account's. The owner first: it only changes to the signed-in
      // account (a change of that drops the event below) or, when a deleted
      // account is wiped with its rows, to null.
      final owner = await _owner.read();
      if (owner == null || owner == userId) {
        reminderSent = (await _reminders.watchAll().first).any(
          (reminder) =>
              reminder.status == ReminderStatus.sent || reminder.status == ReminderStatus.delivered,
        );
      }
    } on Object {
      // The event goes out without the property.
    }
    // The session changes before the consent service hears of it, so the
    // account is checked too: the event must not go to another one.
    if (generation != _generation ||
        _consent.consent != AnalyticsConsent.granted ||
        _session.session?.userId != userId) {
      return;
    }
    captureQuietly(_analytics, _appOpenedEvent, properties: {_reminderSentKey: ?reminderSent});
  }
}
