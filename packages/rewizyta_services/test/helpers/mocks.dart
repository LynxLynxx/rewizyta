import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockAppointmentsRepository() extends Mock implements AppointmentsRepository;

class MockTradesRepository() extends Mock implements TradesRepository;

class MockServiceTypesRepository() extends Mock implements ServiceTypesRepository;

class MockEquipmentRepository() extends Mock implements EquipmentRepository;

class MockVisitsRepository() extends Mock implements VisitsRepository;

class MockVisitItemsRepository() extends Mock implements VisitItemsRepository;

class MockSyncRepository() extends Mock implements SyncRepository;

class MockSyncStateRepository() extends Mock implements SyncStateRepository;

class MockSyncApi() extends Mock implements SyncApi;

class MockReportingService() extends Mock implements ReportingService;

class MockCatalogService() extends Mock implements CatalogService;

class MockDevicesService() extends Mock implements DevicesService;

/// Runs the action directly, counts the transactions and tells whether one
/// is open.
final class FakeTransactionRunner() implements TransactionRunner {
  int runs = 0;
  bool isRunning = false;

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    runs++;
    isRunning = true;
    try {
      return await action();
    } finally {
      isRunning = false;
    }
  }
}

/// `sync_state` in memory; [inTransaction] records whether each write ran
/// inside [transaction].
final class FakeSyncStateRepository({final FakeTransactionRunner? transaction})
    implements SyncStateRepository {
  final values = <SyncStateKey, String>{};
  final inTransaction = <SyncStateKey, bool>{};

  @override
  Future<String?> read(SyncStateKey key) async => values[key];

  @override
  Future<void> write(SyncStateKey key, String? value) async {
    inTransaction[key] = transaction?.isRunning ?? false;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
