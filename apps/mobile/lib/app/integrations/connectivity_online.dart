import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

/// connectivity_plus as `SyncService` reads it: online while any network is
/// up. A network without internet still counts; the sync's own call finds
/// that out. Emits the current connection on listen and every time the app
/// resumes, because iOS drops the changes made in the background.
Stream<bool> isOnline(Connectivity connectivity) => Stream.multi((controller) {
  void add(List<ConnectivityResult> results) =>
      controller.add(results.any((result) => result != ConnectivityResult.none));
  StreamSubscription<void> listen() =>
      connectivity.onConnectivityChanged.listen(add, onError: controller.addError);

  var changes = listen();
  final lifecycle = AppLifecycleListener(
    onResume: () {
      // The plugin leaves out a change equal to the last one this
      // subscription saw, so after a check says "none", a return to that same
      // Wi-Fi would never arrive: start a new subscription. It listens before
      // the old one goes, so the platform side never stops.
      final previous = changes;
      changes = listen();
      unawaited(previous.cancel());
      unawaited(
        connectivity.checkConnectivity().then(add, onError: controller.addError),
      );
    },
  );
  controller.onCancel = () {
    lifecycle.dispose();
    return changes.cancel();
  };
});
