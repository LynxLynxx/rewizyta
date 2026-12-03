import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/auth/user_session_observer.dart';

final class UserSessionObserverImpl() implements UserSessionObserver {
  UserSession? _session;
  final _controller = StreamController<UserSession?>.broadcast();

  @override
  UserSession? get session => _session;

  @override
  set session(UserSession? value) {
    if (value == _session) return;
    _session = value;
    _controller.add(value);
  }

  @override
  Stream<UserSession?> watchSession() => Stream.multi((controller) {
    // Seed and subscribe in the same listen() call, so no change published
    // in between can slip past.
    controller.add(_session);
    final subscription = _controller.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> dispose() => _controller.close();
}
