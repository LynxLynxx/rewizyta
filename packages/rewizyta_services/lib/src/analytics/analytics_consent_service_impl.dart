import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/analytics/analytics_consent_service.dart';
import 'package:rewizyta_services/src/analytics/analytics_service.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';

/// The stored value is `granted:<user id>` or `refused:<user id>`.
final class AnalyticsConsentServiceImpl(
  final AnalyticsService _analytics,
  final AppSettingsRepository _settings,
  final TransactionRunner _transaction,
  final UserSessionObserver _session, {

  /// Whether the build has a PostHog key.
  required final bool available,
}) implements AnalyticsConsentService {
  final _controller = StreamController<AnalyticsConsent>.broadcast();
  StreamSubscription<UserSession?>? _subscription;
  AnalyticsConsent _consent = AnalyticsConsent.unavailable;

  /// Grows with every session change and answer, so an older one still waiting
  /// stops: a late read must never switch analytics on.
  int _generation = 0;

  @override
  AnalyticsConsent get consent => _consent;

  @override
  void init() {
    if (!available) return;
    _subscription ??= _session.watchSession().listen(_onSession);
  }

  @override
  Stream<AnalyticsConsent> watch() => Stream.multi((controller) {
    controller.add(_consent);
    final subscription = _controller.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> setGranted({required bool granted}) async {
    final userId = _session.session?.userId;
    if (!available || userId == null) return;
    final generation = ++_generation;
    final answer = granted ? AnalyticsConsent.granted : AnalyticsConsent.refused;
    // A withdrawal switches the adapter off at once, even if the write then
    // fails; a restart or the next sign-in reads the old answer again. Not
    // awaited before the write, so answers are stored in the order given.
    final off = granted ? null : _analytics.setEnabled(enabled: false);
    await _transaction.run(() async {
      if (_session.session?.userId != userId) {
        // A grant needs its account still signed in. A withdrawal still takes
        // back that account's own grant, or it would hold at the next sign-in.
        if (granted) return;
        final stored = await _settings.read(AppSettingKey.analyticsConsent);
        if (stored != '${AnalyticsConsent.granted.name}:$userId') return;
      }
      await _settings.write(AppSettingKey.analyticsConsent, '${answer.name}:$userId');
    });
    await off;
    if (!_isCurrent(generation, userId)) return;
    await _apply(userId, answer, generation);
  }

  @override
  Future<void> dispose() async {
    _generation++;
    await _subscription?.cancel();
    await _controller.close();
  }

  Future<void> _onSession(UserSession? session) async {
    final generation = ++_generation;
    final userId = session?.userId;
    _emit(AnalyticsConsent.unavailable);
    // Both switch the adapter before anything is awaited.
    await Future.wait([
      _analytics.setEnabled(enabled: false),
      if (userId == null) _analytics.reset(),
    ]);
    if (userId == null || !_isCurrent(generation, userId)) return;
    final stored = await _settings.read(AppSettingKey.analyticsConsent);
    if (!_isCurrent(generation, userId)) return;
    // Another account's answer is no answer.
    final answer = [
      AnalyticsConsent.granted,
      AnalyticsConsent.refused,
    ].where((consent) => stored == '${consent.name}:$userId').firstOrNull;
    await _apply(userId, answer ?? AnalyticsConsent.undecided, generation);
  }

  Future<void> _apply(String userId, AnalyticsConsent consent, int generation) async {
    if (consent == AnalyticsConsent.granted) {
      await _analytics.identify(userId);
      if (!_isCurrent(generation, userId)) return;
      await _analytics.setEnabled(enabled: true);
    } else {
      await _analytics.setEnabled(enabled: false);
    }
    if (_isCurrent(generation, userId)) _emit(consent);
  }

  bool _isCurrent(int generation, String userId) =>
      generation == _generation && _session.session?.userId == userId;

  void _emit(AnalyticsConsent consent) {
    if (consent == _consent || _controller.isClosed) return;
    _consent = consent;
    _controller.add(consent);
  }
}
