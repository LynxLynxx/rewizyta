import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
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

class MockProfilesRepository() extends Mock implements ProfilesRepository;

class MockSyncApi() extends Mock implements SyncApi;

class MockReportingService() extends Mock implements ReportingService;

class MockCatalogService() extends Mock implements CatalogService;

class MockDevicesService() extends Mock implements DevicesService;

/// A pulled profile holding the schema's planner defaults unless told
/// otherwise.
Profile profile({int slotMinutes = 60, double? homeLat, double? homeLng}) => Profile(
  userId: 'u1',
  smsTemplate: 'Dzień dobry',
  reminderOffsetsDays: const [30, 7],
  smsBalance: 0,
  timezone: 'Europe/Warsaw',
  workStart: '08:00:00',
  workEnd: '16:00:00',
  slotsPerDay: 8,
  slotMinutes: slotMinutes,
  travelSpeedKmh: 40,
  routeMode: RouteMode.nearestNeighbour,
  homeLat: homeLat,
  homeLng: homeLng,
  createdAt: DateTime.utc(2026, 11),
  updatedAt: DateTime.utc(2026, 11),
);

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
