import 'package:drift/native.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

class MockRemindersService() extends Mock implements RemindersService;

/// Turning a client's reminders off over a real database: the client row and
/// the cancelled reminders commit together or not at all.
void main() {
  final stamp = DateTime.utc(2026);
  late AppDatabase db;
  late RemindersRepository rows;
  late RemindersService reminders;

  ClientsService service(RemindersService cancelling) {
    final transaction = TransactionRunnerImpl(db);
    final equipmentRepo = EquipmentRepositoryImpl(db);
    final serviceTypes = ServiceTypesRepositoryImpl(db);
    final visits = VisitsRepositoryImpl(db);
    final analytics = FakeAnalyticsService();
    return ClientsServiceImpl(
      ClientsRepositoryImpl(db),
      EquipmentServiceImpl(equipmentRepo, serviceTypes, visits, transaction),
      VisitsServiceImpl(
        visits,
        VisitItemsRepositoryImpl(db),
        equipmentRepo,
        serviceTypes,
        AppointmentsRepositoryImpl(db),
        transaction,
        analytics,
      ),
      transaction,
      MockGeocodingService(),
      cancelling,
      analytics,
    );
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    rows = RemindersRepositoryImpl(db);
    reminders = RemindersServiceImpl(rows, TransactionRunnerImpl(db));
    await ClientsRepositoryImpl(
      db,
    ).upsert(Client(id: 'c1', name: 'Jan', createdAt: stamp, updatedAt: stamp));
    await rows.upsert(
      Reminder(
        id: 'r1',
        clientId: 'c1',
        kind: ReminderKind.due,
        dueOn: DateTime.utc(2027),
        offsetDays: 30,
        sendAt: stamp,
        phone: '+48601234567',
        body: 'x',
        createdAt: stamp,
        updatedAt: stamp,
      ),
    );
  });

  tearDown(() => db.close());

  Future<ReminderStatus> status() async => (await reminders.watchAll().first).single.status;

  test('S464: saving it off cancels the pending reminder', () async {
    await service(reminders).saveClient(id: 'c1', name: 'Jan', remindersEnabled: false);

    expect((await ClientsRepositoryImpl(db).find('c1'))!.remindersEnabled, isFalse);
    expect(await status(), ReminderStatus.cancelled);
  });

  test('S464: a failure after the cancel rolls back the row and the cancel', () async {
    final failing = MockRemindersService();
    when(() => failing.cancelPending('c1')).thenAnswer((_) async {
      await reminders.cancelPending('c1');
      throw const ClientNotFoundException('c1');
    });

    await expectLater(
      service(failing).saveClient(id: 'c1', name: 'Jan', remindersEnabled: false),
      throwsA(isA<ClientNotFoundException>()),
    );

    expect((await ClientsRepositoryImpl(db).find('c1'))!.remindersEnabled, isTrue);
    expect(await status(), ReminderStatus.pending);
  });
}
