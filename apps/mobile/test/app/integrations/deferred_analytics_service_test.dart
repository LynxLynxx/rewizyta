import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/integrations/deferred_analytics_service.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockAnalyticsService() extends Mock implements AnalyticsService;

void main() {
  test('resolves the adapter on a call, not before, and passes the call on', () async {
    final adapter = MockAnalyticsService();
    when(() => adapter.capture('client_added')).thenAnswer((_) async {});
    var resolved = 0;
    final deferred = DeferredAnalyticsService(() {
      resolved++;
      return adapter;
    });
    expect(resolved, 0);

    await deferred.capture('client_added');

    expect(resolved, 1);
    verify(() => adapter.capture('client_added')).called(1);
  });
}
