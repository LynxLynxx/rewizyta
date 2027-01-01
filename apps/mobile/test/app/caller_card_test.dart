import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:rewizyta/app/caller_card.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta/main.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const channel = MethodChannel('org.rsapps.rewizyta/caller_card');
  const posthog = MethodChannel('posthog_flutter');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const local = AppConfig(supabaseUrl: '', supabaseKey: '', posthogApiKey: '', posthogHost: '');
  const backend = AppConfig(
    supabaseUrl: 'https://backend.invalid',
    supabaseKey: 'sb_publishable_test',
    posthogApiKey: '',
    posthogHost: '',
  );
  late Directory temp;
  late Map<String, String> keystore;
  late List<Object?> answers;
  late List<bool> openAtAnswer;
  late List<MethodCall> paths;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('rewizyta_caller_card');
    keystore = {};
    answers = [];
    openAtAnswer = [];
    paths = [];
    FlutterSecureStorage.setMockInitialValues(keystore);
    messenger
      ..setMockMethodCallHandler(pathProvider, (call) async {
        paths.add(call);
        return temp.path;
      })
      ..setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'answer');
        answers.add(call.arguments);
        openAtAnswer.add(Dependencies.instance.isInitialized);
        return null;
      });
  });

  tearDown(() async {
    await Dependencies.instance.reset;
    messenger
      ..setMockMethodCallHandler(pathProvider, null)
      ..setMockMethodCallHandler(channel, null);
    temp.deleteSync(recursive: true);
  });

  /// Writes the database as the app does: clients named [names], all with the
  /// fixture number, synced for [owner].
  Future<void> book(List<String> names, {String? owner}) async {
    await Dependencies.instance.init(config: local);
    final clients = GetIt.instance<ClientsService>();
    for (final name in names) {
      await clients.saveClient(name: name, phone: '+48 601 234 567');
    }
    await GetIt.instance<SyncStateRepository>().write(SyncStateKey.userId, owner);
    await Dependencies.instance.reset;
    paths.clear();
  }

  /// A session as supabase_flutter stores it.
  void signIn(String userId) => keystore[SecureAuthStorage.sessionKey] = jsonEncode({
    'access_token': 'token',
    'user': {'id': userId},
  });

  /// What a lookup of [number] answers, the only answer it sends.
  Future<Object?> lookUp({AppConfig config = local, String number = '601234567'}) async {
    answers.clear();
    openAtAnswer.clear();
    await answerCallerCard(config, number);
    expect(answers, hasLength(1));
    expect(openAtAnswer, [false], reason: 'the database is closed before the answer');
    return answers.single;
  }

  /// What the card of the only client, [name], answers.
  Future<Map<String, String>> only(String name) async {
    await Dependencies.instance.init(config: local);
    final id = (await GetIt.instance<ClientsService>().findByPhone('601234567')).single.id;
    await Dependencies.instance.reset;
    final l10n = lookupAppLocalizations(const Locale('pl'));
    return {'name': name, 'clientId': id, 'openLabel': l10n.callerCardOpen};
  }

  test('S121, S370: one client with the number gives the name and what opens it', () async {
    await book(['Jan Kowalski']);
    final card = await only('Jan Kowalski');

    expect(await lookUp(), card);
    expect(await lookUp(number: '+48601234567'), card);
  });

  test('S121, S370: two clients with the number give both names, sorted, and no id', () async {
    await book(['Jan Kowalski', 'Adam']);

    expect(await lookUp(), {'name': 'Adam, Jan Kowalski'});
  });

  test('S121: no client with the number gives null', () async {
    await book(['Jan Kowalski']);

    expect(await lookUp(number: '100000001'), isNull);
    expect(await lookUp(number: ''), isNull);
  });

  test('S121: a missing database gives null, is not created, and logs the type only', () async {
    final log = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    addTearDown(() => debugPrint = print);

    expect(await lookUp(), isNull);

    expect(temp.listSync(), isEmpty);
    expect(keystore, isEmpty);
    expect(log, ['Caller card lookup failed: DatabaseEncryptionException']);
  });

  test('S440: its engine prints the type only of an unhandled error', () async {
    final log = <String?>[];
    final print = debugPrint;
    final onError = FlutterError.onError;
    final onPlatformError = PlatformDispatcher.instance.onError;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    addTearDown(() {
      debugPrint = print;
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = onPlatformError;
    });

    await callerCard([]);
    log.clear();
    PlatformDispatcher.instance.onError!(StateError('+48601234567'), StackTrace.empty);
    FlutterError.onError!(FlutterErrorDetails(exception: Exception('Jan Kowalski')));

    expect(log, ['Caller card failed: StateError', 'Caller card failed: _Exception']);
  });

  test('a send that fails is not repeated, and logs the type only', () async {
    final log = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    addTearDown(() => debugPrint = print);
    var sends = 0;
    messenger.setMockMethodCallHandler(channel, (call) {
      sends++;
      return Future.error(PlatformException(code: 'x', message: 'Jan Kowalski'));
    });
    await book(['Jan Kowalski']);

    await answerCallerCard(local, '601234567');

    expect(sends, 1);
    expect(log, ['Caller card answer failed: PlatformException']);
  });

  test('a read of the details that fails gives no card', () async {
    await book(['Jan Kowalski']);
    await Dependencies.instance.init(config: local);
    await GetIt.instance<AppDatabase>().customStatement('DROP TABLE visits');
    await Dependencies.instance.reset;

    expect(await lookUp(), isNull);
  });

  test('S280: one client gives the full card without deleted rows, two only names', () async {
    final l10n = lookupAppLocalizations(const Locale('pl'));
    final today = calendarDay(DateTime.now());
    final lastVisit = today.subtract(const Duration(days: 400));
    await Dependencies.instance.init(config: local);
    final client = await GetIt.instance<ClientsService>().saveClient(
      name: 'Jan Kowalski',
      phone: '+48 601 234 567',
      addressLine: 'ul. Testowa 1',
      postalCode: '00-001',
      town: 'Testowo',
    );
    final catalog = GetIt.instance<CatalogService>();
    await catalog.addTrade('Trade');
    final trade = (await catalog.watchTrades().first).single;
    await catalog.saveServiceType(tradeId: trade.id, name: 'Service', cycleMonths: 12);
    final type = (await catalog.watchServiceTypes().first).single;
    final equipment = GetIt.instance<EquipmentService>();
    Future<String> add([String? label]) async => (await equipment.saveEquipment(
      clientId: client.id,
      serviceTypeId: type.id,
      label: label,
    )).id;
    final unvisited = await add();
    final visited = await add('Kitchen');
    final deleted = await add('Deleted');
    final visits = GetIt.instance<VisitsService>();
    Future<String> visit(DateTime doneAt, String equipmentId) async => (await visits.saveVisit(
      clientId: client.id,
      doneAt: doneAt,
      equipmentIds: {equipmentId},
    )).id;
    await visit(lastVisit, visited);
    await visits.deleteVisit(await visit(today, unvisited));
    await equipment.deleteEquipment(deleted);
    final due = (await equipment.findByClient(client.id))
        .singleWhere((item) => item.id == visited)
        .nextDueAt!;
    await Dependencies.instance.reset;

    expect(await lookUp(), {
      'name': 'Jan Kowalski',
      'status': l10n.dueOverdue(today.difference(due).inDays),
      'tag': 'overdue',
      'equipment': 'Kitchen, Service',
      'lastVisitLabel': l10n.clientFormLastVisit,
      'lastVisit': formatDate(lastVisit),
      'address': 'ul. Testowa 1, 00-001 Testowo',
      'clientId': client.id,
      'openLabel': l10n.callerCardOpen,
    });

    await book(['Adam']);

    expect(await lookUp(), {'name': 'Adam, Jan Kowalski'});
  });

  test('S121: with a backend, the session of the synced account gives the name', () async {
    await book(['Jan Kowalski'], owner: 'u1');
    final card = await only('Jan Kowalski');
    signIn('u1');

    expect(await lookUp(config: backend), card);
  });

  test('S121: with a backend and no session, the database is not opened', () async {
    await book(['Jan Kowalski'], owner: 'u1');

    expect(await lookUp(config: backend), isNull);
    expect(paths, isEmpty);
  });

  test('S121: with a backend, another account or an unreadable session gives null', () async {
    await book(['Jan Kowalski'], owner: 'u1');

    signIn('u2');
    expect(await lookUp(config: backend), isNull);
    for (final session in ['not json', '{}', '{"user":{}}']) {
      keystore[SecureAuthStorage.sessionKey] = session;
      expect(await lookUp(config: backend), isNull, reason: session);
    }
  });

  test('S121: with a backend, rows no account has synced give null', () async {
    await book(['Jan Kowalski']);
    signIn('u1');

    expect(await lookUp(config: backend), isNull);
  });

  test('S121: with a PostHog key nothing reaches the SDK', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(posthog, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(posthog, null));
    await book(['Jan Kowalski']);
    final card = await only('Jan Kowalski');
    const config = AppConfig(
      supabaseUrl: '',
      supabaseKey: '',
      posthogApiKey: 'phc_test',
      posthogHost: 'https://reports.invalid',
    );

    expect(await lookUp(config: config), card);
    await pumpEventQueue();

    expect(calls, isEmpty);
  });

  test('the lookup builds neither reporting nor analytics', () async {
    await Dependencies.instance.init(config: local, readOnly: true);

    GetIt.instance<ClientsService>();
    GetIt.instance<SyncOwnerService>();
    GetIt.instance<EquipmentService>();
    GetIt.instance<CatalogService>();
    GetIt.instance<VisitsService>();

    expect(GetIt.instance.checkLazySingletonInstanceExists<ReportingService>(), isFalse);
    expect(GetIt.instance.checkLazySingletonInstanceExists<AnalyticsService>(), isFalse);
  });
}
