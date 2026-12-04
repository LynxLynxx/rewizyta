import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:test/test.dart';

void main() {
  late SyncStatusObserverImpl observer;

  setUp(() => observer = SyncStatusObserverImpl());
  tearDown(() => observer.dispose());

  test('starts idle with nothing pending', () {
    expect(observer.status, const SyncStatus());
  });

  test('watchStatus replays the current status, then every change', () async {
    observer.status = const SyncStatus(pendingCount: 2);
    final seen = <SyncStatus>[];
    final subscription = observer.watchStatus().listen(seen.add);
    await pumpEventQueue();

    observer
      ..status = const SyncStatus(pendingCount: 2, isSyncing: true)
      ..status = const SyncStatus(pendingCount: 2, isSyncing: true);
    await pumpEventQueue();
    await subscription.cancel();

    expect(seen, const [
      SyncStatus(pendingCount: 2),
      SyncStatus(pendingCount: 2, isSyncing: true),
    ]);
  });

  test('copyWith clears the last error and keeps the rest', () {
    const status = SyncStatus(
      pendingCount: 1,
      lastError: SyncFailure.offline,
      restoredUserId: 'user-1',
    );

    expect(
      status.copyWith(lastError: const Optional.empty()),
      const SyncStatus(pendingCount: 1, restoredUserId: 'user-1'),
    );
  });
}
