import 'dart:async';

import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/sync/sync_status_observer.dart';

final class SyncStatusObserverImpl() implements SyncStatusObserver {
  SyncStatus _status = const SyncStatus();
  final _controller = StreamController<SyncStatus>.broadcast();

  @override
  SyncStatus get status => _status;

  @override
  set status(SyncStatus value) {
    if (value == _status) return;
    _status = value;
    _controller.add(value);
  }

  @override
  Stream<SyncStatus> watchStatus() => Stream.multi((controller) {
    // Seed and subscribe in the same listen() call, so no change published
    // in between can slip past.
    controller.add(_status);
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
