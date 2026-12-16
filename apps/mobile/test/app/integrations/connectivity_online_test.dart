import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/integrations/connectivity_online.dart';

/// The plugin: a subscription never gets a change equal to its last one.
class _FakeConnectivity() extends Fake implements Connectivity {
  final changes = StreamController<List<ConnectivityResult>>.broadcast();
  List<ConnectivityResult> current = [ConnectivityResult.none];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => changes.stream.distinct(listEquals);

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => current;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeConnectivity connectivity;
  late List<bool> seen;
  late StreamSubscription<bool> subscription;

  setUp(() {
    connectivity = _FakeConnectivity();
    seen = [];
    subscription = isOnline(connectivity).listen(seen.add);
  });

  tearDown(() async {
    await subscription.cancel();
    await connectivity.changes.close();
  });

  Future<void> resume() async {
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
  }

  test('online while any network is up', () async {
    connectivity.changes
      ..add([ConnectivityResult.none])
      ..add([ConnectivityResult.mobile])
      ..add([ConnectivityResult.wifi, ConnectivityResult.vpn])
      ..add([]);
    await pumpEventQueue();

    expect(seen, [false, true, true, false]);
  });

  test('a resume checks the connection again', () async {
    connectivity.changes.add([ConnectivityResult.wifi]);
    await pumpEventQueue();

    await resume();

    expect(seen, [true, false]);
  });

  test('after a resume offline, the return of the same network still arrives', () async {
    connectivity.changes.add([ConnectivityResult.wifi]);
    await pumpEventQueue();
    await resume();

    connectivity.changes.add([ConnectivityResult.wifi]);
    await pumpEventQueue();

    expect(seen, [true, false, true]);
  });

  test('stops checking once cancelled', () async {
    await subscription.cancel();

    await resume();

    expect(seen, isEmpty);
    expect(connectivity.changes.hasListener, isFalse);
  });
}
