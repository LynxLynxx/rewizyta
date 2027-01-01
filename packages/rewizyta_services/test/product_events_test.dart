import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

/// The services of the three events over a real database, behind the real
/// consent service.
void main() {
  late AppDatabase db;
  late UserSessionObserver session;
  late FakeAnalyticsService analytics;
  late AnalyticsConsentService consent;
  late ClientsService clients;
  late VisitsService visits;
  late UsageService usage;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    session = UserSessionObserverImpl();
    analytics = FakeAnalyticsService();
    final transaction = TransactionRunnerImpl(db);
    final equipmentRepo = EquipmentRepositoryImpl(db);
    final serviceTypes = ServiceTypesRepositoryImpl(db);
    final visitsRepo = VisitsRepositoryImpl(db);
    final reminders = RemindersServiceImpl(RemindersRepositoryImpl(db), transaction);
    consent = AnalyticsConsentServiceImpl(
      analytics,
      AppSettingsRepositoryImpl(db),
      transaction,
      session,
      available: true,
    )..init();
    visits = VisitsServiceImpl(
      visitsRepo,
      VisitItemsRepositoryImpl(db),
      equipmentRepo,
      serviceTypes,
      AppointmentsRepositoryImpl(db),
      transaction,
      analytics,
    );
    clients = ClientsServiceImpl(
      ClientsRepositoryImpl(db),
      EquipmentServiceImpl(equipmentRepo, serviceTypes, visitsRepo, transaction),
      visits,
      transaction,
      MockGeocodingService(),
      reminders,
      analytics,
    );
    usage = UsageServiceImpl(
      analytics,
      consent,
      reminders,
      SyncOwnerServiceImpl(SyncStateRepositoryImpl(db)),
      session,
    )..init();
    await serviceTypes.upsert(
      ServiceType(
        id: 'yearly',
        name: 'Przegląd',
        cycleMonths: 12,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
    session.session = const UserSession(userId: 'u1');
    await pumpEventQueue();
  });

  tearDown(() async {
    await usage.dispose();
    await consent.dispose();
    await session.dispose();
    await db.close();
  });

  /// A new client with a last visit, then a visit, every field filled.
  Future<void> work() async {
    final client = await clients.saveClientWithEquipment(
      name: 'Jan Kowalski',
      phone: '+48 601 234 567',
      addressLine: 'ul. Testowa 1',
      town: 'Testowo',
      postalCode: '00-001',
      note: 'note',
      equipment: [
        EquipmentDraft(
          serviceTypeId: 'yearly',
          label: 'Kitchen',
          lastVisitAt: DateTime.utc(2025, 10, 14),
        ),
      ],
    );
    final equipment = await db
        .customSelect(
          'SELECT id FROM equipment WHERE client_id = ?',
          variables: [Variable(client.id)],
        )
        .getSingle();
    await visits.saveVisit(
      clientId: client.id,
      doneAt: DateTime.utc(2026, 10, 22),
      equipmentIds: {equipment.read<String>('id')},
      priceGrosze: 20000,
      note: 'note',
    );
    await clients.importContacts(const [
      PickedContact(name: 'Anna Testowa', phone: '100 000 001', town: 'Testowo'),
    ]);
    await pumpEventQueue();
  }

  test('S357: the events hold only the names and the key of the table', () async {
    await consent.setGranted(granted: true);
    await pumpEventQueue();
    await work();

    expect(
      [for (final event in analytics.events) (event.name, event.properties.toString())],
      [
        ('app_opened', '{reminder_sent: false}'),
        ('client_added', '{}'),
        ('visit_recorded', '{}'),
        ('client_added', '{}'),
      ],
    );
  });

  test('an account that has not answered sends nothing after one that agreed', () async {
    await consent.setGranted(granted: true);
    await pumpEventQueue();
    analytics.events.clear();

    session.session = null;
    await pumpEventQueue();
    session.session = const UserSession(userId: 'u2');
    await pumpEventQueue();
    await work();

    expect(analytics.events, isEmpty);
  });

  test('without consent nothing is sent, and nothing from before is sent later', () async {
    await work();
    expect(analytics.events, isEmpty);

    await consent.setGranted(granted: false);
    await work();
    expect(analytics.events, isEmpty);

    await consent.setGranted(granted: true);
    await pumpEventQueue();

    expect(analytics.names, ['app_opened']);
  });
}
