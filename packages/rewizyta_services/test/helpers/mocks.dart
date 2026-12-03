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

/// Runs the action directly and counts the transactions.
final class FakeTransactionRunner() implements TransactionRunner {
  int runs = 0;

  @override
  Future<T> run<T>(Future<T> Function() action) {
    runs++;
    return action();
  }
}
