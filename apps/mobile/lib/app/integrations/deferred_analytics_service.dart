import 'package:rewizyta_services/rewizyta_services.dart';

/// Resolves the real adapter on the first call. The clients and visits services
/// hold one, so the read-only caller card builds them without building
/// analytics.
final class DeferredAnalyticsService(final AnalyticsService Function() _resolve)
    implements AnalyticsService {
  @override
  Future<void> init() => _resolve().init();

  @override
  Future<void> capture(String event, {Map<String, Object?> properties = const {}}) =>
      _resolve().capture(event, properties: properties);

  @override
  Future<void> screen(String name) => _resolve().screen(name);

  @override
  Future<void> identify(String userId, {Map<String, Object?> properties = const {}}) =>
      _resolve().identify(userId, properties: properties);

  @override
  Future<void> reset() => _resolve().reset();

  @override
  Future<void> setEnabled({required bool enabled}) => _resolve().setEnabled(enabled: enabled);
}
