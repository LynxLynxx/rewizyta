import 'dart:async';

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

class MockGeocodingService() extends Mock implements GeocodingService;

class MockSyncApi() extends Mock implements SyncApi;

class MockAccountApi() extends Mock implements AccountApi;

class MockSyncService() extends Mock implements SyncService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

/// [holdSession] is real: it runs the action and [isHeld] is true meanwhile.
class MockAuthService() extends Mock implements AuthService {
  bool isHeld = false;

  /// Runs before the action, as what happens while a hold waits.
  void Function()? onHold;

  @override
  Future<T> holdSession<T>(Future<T> Function() action) async {
    onHold?.call();
    isHeld = true;
    try {
      return await action();
    } finally {
      isHeld = false;
    }
  }
}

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
/// is open, a nested one ending included. It cannot roll back: atomicity is
/// tested on a real database (sync_composition_test.dart).
final class FakeTransactionRunner() implements TransactionRunner {
  int runs = 0;
  int _depth = 0;

  bool get isRunning => _depth > 0;

  @override
  Future<T> run<T>(Future<T> Function() action) async {
    runs++;
    _depth++;
    try {
      return await action();
    } finally {
      _depth--;
    }
  }
}

/// `sync_state` in memory; [inTransaction] records whether each write ran
/// inside [transaction].
final class FakeSyncStateRepository({final FakeTransactionRunner? transaction})
    implements SyncStateRepository {
  final values = <SyncStateKey, String>{};
  final inTransaction = <SyncStateKey, bool>{};

  /// A write of this key throws, as a locked database does.
  SyncStateKey? failingWrite;

  @override
  Future<String?> read(SyncStateKey key) async => values[key];

  @override
  Future<void> write(SyncStateKey key, String? value) async {
    if (key == failingWrite) throw StateError('database is locked');
    inTransaction[key] = transaction?.isRunning ?? false;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

/// A push adapter whose token the test sets and rotates; with [pending],
/// `getToken()` waits for the test to complete it.
final class FakePushNotificationsService() implements PushNotificationsService {
  String? token;
  Completer<String?>? pending;
  final refreshes = StreamController<String>.broadcast();

  @override
  Future<String?> getToken() => pending?.future ?? Future.value(token);

  @override
  Stream<String> get onTokenRefresh => refreshes.stream;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Stream<PushMessage> get onMessage => const Stream.empty();

  @override
  Stream<PushMessage> get onMessageOpened => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

class MockAppSettingsRepository() extends Mock implements AppSettingsRepository;

/// The switch and the account id as the real adapter keeps them; an event is
/// kept only while both let it through.
final class FakeAnalyticsService() implements AnalyticsService {
  String? userId;
  bool enabled = false;
  final calls = <String>[];
  final events =
      <({String name, Map<String, Object?> properties, String userId, bool inTransaction})>[];

  /// Tells whether the event came from inside a transaction.
  bool Function()? isInTransaction;

  /// What `capture` returns or throws instead of completing.
  Future<void> Function()? onCapture;

  bool get sends => enabled && userId != null;

  List<String> get names => [for (final event in events) event.name];

  /// Signed in and agreed.
  void grant([String id = 'u1']) {
    userId = id;
    enabled = true;
  }

  @override
  Future<void> identify(String userId, {Map<String, Object?> properties = const {}}) async {
    this.userId = userId;
    calls.add('identify $userId');
  }

  @override
  Future<void> setEnabled({required bool enabled}) async {
    this.enabled = enabled;
    calls.add('setEnabled $enabled');
  }

  @override
  Future<void> reset() async {
    userId = null;
    enabled = false;
    calls.add('reset');
  }

  @override
  Future<void> init() async {}

  @override
  Future<void> capture(String event, {Map<String, Object?> properties = const {}}) {
    if (sends) {
      events.add((
        name: event,
        properties: properties,
        userId: userId!,
        inTransaction: isInTransaction?.call() ?? false,
      ));
    }
    return onCapture?.call() ?? Future.value();
  }

  @override
  Future<void> screen(String name) async {}
}

/// Every way an adapter can fail a caller that waits for it.
final analyticsFailures = <String, Future<void> Function()>{
  'throws': () => throw StateError('no SDK'),
  'fails': () => Future.error(StateError('no SDK')),
  'never completes': () => Completer<void>().future,
};
