import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/integrations/connectivity_online.dart';

void main() {
  test('online while any network is up', () {
    final changes = Stream.fromIterable([
      [ConnectivityResult.none],
      [ConnectivityResult.mobile],
      [ConnectivityResult.wifi, ConnectivityResult.vpn],
      <ConnectivityResult>[],
    ]);

    expect(isOnline(changes), emitsInOrder([false, true, true, false]));
  });
}
