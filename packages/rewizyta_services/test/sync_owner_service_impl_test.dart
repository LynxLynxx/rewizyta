import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

class MockSyncStateRepository() extends Mock implements SyncStateRepository;

void main() {
  test('reads the account the local rows belong to', () async {
    final state = MockSyncStateRepository();
    when(() => state.read(SyncStateKey.userId)).thenAnswer((_) async => 'u1');

    expect(await SyncOwnerServiceImpl(state).read(), 'u1');
  });
}
