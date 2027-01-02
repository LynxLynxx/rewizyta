// Round trip of the app's real sync code against `sync_push` / `sync_pull` on
// a local Supabase. Opt-in and excluded from `melos run test`: with the stack
// up (`supabase start && supabase db reset` from the repo root), run
// `melos run test:integration`, which passes the keys from `supabase status`
// as the --dart-defines below. CI: .github/workflows/integration.yml.
@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:rewizyta/app/integrations/supabase_auth_api.dart';
import 'package:rewizyta/app/integrations/supabase_sync_api.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AdminUserAttributes, AuthClientOptions, AuthFlowType, SupabaseClient;

// No defaults: the values come from the running stack, never from the repo.
const _url = String.fromEnvironment('SUPABASE_URL');
const _publishable = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _serviceRole = String.fromEnvironment('SUPABASE_SERVICE_ROLE_KEY');
const _dbUrl = String.fromEnvironment('DB_URL');
const _password = 'harness-Passw0rd!';

/// Every exchange and report, in a temp dir printed at the start; dumped
/// when a scenario fails.
final _log = File(
  '${Directory.systemTemp.createTempSync('rewizyta_round_trip').path}/round_trip.log',
);
void log(String line) => _log.writeAsStringSync('$line\n', mode: FileMode.append);

// ---------------------------------------------------------------------------
// Fakes for what has no local stand-in
// ---------------------------------------------------------------------------

final class _Exchange(
  final String phone,
  final String function,
  final String request,
  final int status,
  final String response,
) {
  Map<String, dynamic> get json => jsonDecode(response) as Map<String, dynamic>;
  Map<String, dynamic> get requestJson => jsonDecode(request) as Map<String, dynamic>;

  @override
  String toString() => '[$phone] $function $status\n  > $request\n  < $response';
}

/// Records every sync RPC's body both ways; `offline` fails every request.
final class _RecordingHttp(final String phone) extends http.BaseClient {
  final _inner = http.Client();
  final exchanges = <_Exchange>[];
  bool offline = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw const SocketException('harness: offline');
    final path = request.url.path;
    if (!path.contains('/rpc/sync_')) return await _inner.send(request);
    final body = request is http.Request ? request.body : '';
    final response = await _inner.send(request);
    final bytes = await response.stream.toBytes();
    final exchange = _Exchange(
      phone,
      path.split('/').last,
      body,
      response.statusCode,
      utf8.decode(bytes),
    );
    exchanges.add(exchange);
    log(exchange.toString());
    return http.StreamedResponse(
      Stream.value(bytes),
      response.statusCode,
      contentLength: bytes.length,
      request: response.request,
      headers: response.headers,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}

final class _RecordingReporting() implements ReportingService {
  final errors = <String>[];
  final logs = <String>[];

  @override
  Future<void> init() async {}

  @override
  Future<void> recordError(
    Object error,
    StackTrace stackTrace, {
    String? reason,
    bool fatal = false,
  }) async {
    errors.add('$reason: $error');
    _logLine('REPORT error $reason: $error');
  }

  @override
  void log(String message) {
    logs.add(message);
    _logLine('REPORT log $message');
  }

  @override
  void setUserIdentifier(String? id) {}

  @override
  void setCustomKey(String key, Object value) {}

  @override
  Future<void> setEnabled({required bool enabled}) async {}
}

void _logLine(String line) => log(line);

final class _FakePush(final String? token) implements PushNotificationsService {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<String?> getToken() async => token;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<PushMessage> get onMessage => const Stream.empty();

  @override
  Stream<PushMessage> get onMessageOpened => const Stream.empty();

  @override
  Future<void> deleteToken() async {}
}

final class _FakeGeocoder() implements GeocodingService {
  @override
  Future<LatLng?> locate(String address) async => (lat: 52.2297, lng: 21.0);
}

// ---------------------------------------------------------------------------
// One phone: its own database and Supabase client, wired as dependencies.dart
// ---------------------------------------------------------------------------

final class _Phone(
  final String name, {
  String? pushToken,
  final Duration debounce = const Duration(hours: 1),
}) {
  final _FakePush push = _FakePush(pushToken);
  late final _RecordingHttp http = _RecordingHttp(name);
  late final SupabaseClient supabase = SupabaseClient(
    _url,
    _publishable,
    httpClient: http,
    authOptions: const AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: AuthFlowType.implicit,
    ),
  );
  final db = AppDatabase(NativeDatabase.memory());
  final reporting = _RecordingReporting();
  final session = UserSessionObserverImpl();
  final status = SyncStatusObserverImpl();

  late final transaction = TransactionRunnerImpl(db);
  late final appointmentsRepo = AppointmentsRepositoryImpl(db);
  late final profilesRepo = ProfilesRepositoryImpl(db);
  late final clientsRepo = ClientsRepositoryImpl(db);
  late final devicesRepo = DevicesRepositoryImpl(db);
  late final tradesRepo = TradesRepositoryImpl(db);
  late final serviceTypesRepo = ServiceTypesRepositoryImpl(db);
  late final equipmentRepo = EquipmentRepositoryImpl(db);
  late final visitsRepo = VisitsRepositoryImpl(db);
  late final visitItemsRepo = VisitItemsRepositoryImpl(db);
  late final syncRepo = SyncRepositoryImpl(db);
  late final syncState = SyncStateRepositoryImpl(db);
  late final remindersRepo = RemindersRepositoryImpl(db);

  late final auth = AuthServiceImpl(
    SupabaseAuthApi(supabase.auth),
    session,
    const NoopReportingService(),
    clearExports: () async {},
  );
  late final devices = DevicesServiceImpl(
    push,
    devicesRepo,
    syncState,
    transaction,
    session,
    status,
    reporting,
    platform: DevicePlatform.android,
  );
  late final catalog = CatalogServiceImpl(
    tradesRepo,
    serviceTypesRepo,
    equipmentRepo,
    visitsRepo,
    transaction,
    session,
    syncState,
    status,
    serviceTypeName: (template) =>
        template.localizedName(lookupAppLocalizations(const Locale('pl'))),
  );
  late final sync = SyncServiceImpl(
    SupabaseSyncApi(supabase.rest),
    syncRepo,
    syncState,
    transaction,
    visitsRepo,
    equipmentRepo,
    serviceTypesRepo,
    catalog,
    devices,
    session,
    status,
    reporting,
    online: const Stream.empty(),
    // Only explicit sync() calls (and sign-ins) run: "offline" is not syncing.
    debounce: debounce,
    firstRetry: const Duration(hours: 1),
  );
  late final equipment = EquipmentServiceImpl(
    equipmentRepo,
    serviceTypesRepo,
    visitsRepo,
    transaction,
  );
  late final visits = VisitsServiceImpl(
    visitsRepo,
    visitItemsRepo,
    equipmentRepo,
    serviceTypesRepo,
    appointmentsRepo,
    transaction,
    const NoopAnalyticsService(),
  );
  late final appointments = AppointmentsServiceImpl(
    appointmentsRepo,
    profilesRepo,
    transaction,
  );
  late final clients = ClientsServiceImpl(
    clientsRepo,
    equipment,
    visits,
    transaction,
    _FakeGeocoder(),
    RemindersServiceImpl(remindersRepo, transaction),
    const NoopAnalyticsService(),
  );

  /// bootstrap.dart's order: auth, sync, devices.
  Future<void> start() async {
    auth.init();
    await sync.init();
    devices.init();
  }

  Future<void> signIn(String email, String userId) async {
    await auth.signIn(email: email, password: _password);
    await _until(() => session.session?.userId == userId, '$name session $userId');
  }

  Future<void> signOut() async {
    await auth.signOut();
    await _until(() => session.session == null, '$name signed out');
  }

  /// Syncs until the outbox is empty (bounded); returns what is left.
  Future<List<Map<String, Object?>>> settle({int rounds = 6}) async {
    for (var i = 0; i < rounds; i++) {
      await sync.sync();
      if ((await outbox()).isEmpty) break;
    }
    final left = await outbox();
    if (left.isNotEmpty || sync.status.lastError != null) {
      log('[$name] settle left ${left.length}, lastError ${sync.status.lastError}: $left');
    }
    return left;
  }

  Future<List<Map<String, Object?>>> outbox() => rows('outbox');

  Future<List<Map<String, Object?>>> rows(String table, {String orderBy = 'id'}) async => [
    for (final row in await db.customSelect('SELECT * FROM $table ORDER BY $orderBy').get())
      row.data,
  ];

  Future<Map<String, Object?>?> row(String table, String id) async {
    final result = await db
        .customSelect('SELECT * FROM $table WHERE id = ?', variables: [Variable(id)])
        .getSingleOrNull();
    return result?.data;
  }

  Future<String?> state(SyncStateKey key) => syncState.read(key);

  _Exchange lastPush() => http.exchanges.lastWhere((e) => e.function == 'sync_push');
  _Exchange lastPull() => http.exchanges.lastWhere((e) => e.function == 'sync_pull');

  Future<void> drain({int seconds = 15}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while ((await outbox()).isNotEmpty || sync.status.isSyncing) {
      if (DateTime.now().isAfter(end)) {
        throw TimeoutException('$name outbox never drained: ${await outbox()}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> dispose() async {
    await sync.dispose();
    await devices.dispose();
    await db.close();
    await supabase.dispose();
  }
}

Future<void> _until(bool Function() done, String what, {int seconds = 15}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!done()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

Future<String> psql(String sql) async {
  final result = await Process.run('psql', [_dbUrl, '-v', 'ON_ERROR_STOP=1', '-Atc', sql]);
  if (result.exitCode != 0) throw StateError('psql: ${result.stderr}\n$sql');
  return (result.stdout as String).trim();
}

/// The server received the row's deletion 31 days ago. The trigger would stamp
/// now(), so it is off for this one update.
Future<void> ageDeletion(String table, String id) => psql('''
  begin;
  alter table public.$table disable trigger set_server_updated_at;
  update public.$table set server_updated_at = now() - interval '31 days' where id = '$id';
  alter table public.$table enable trigger set_server_updated_at;
  commit;
''');

Future<List<Map<String, dynamic>>> serverRows(String table, String where) async {
  final out = await psql(
    "select coalesce(jsonb_agg(to_jsonb(t) order by t::text), '[]') from public.$table t where $where",
  );
  return (jsonDecode(out) as List).cast<Map<String, dynamic>>();
}

Future<String> v5(String namespace, String name) =>
    psql("select extensions.uuid_generate_v5('$namespace'::uuid, '$name')");

String _v4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// A table dump minus the columns that may legitimately differ per phone.
List<Map<String, Object?>> _comparable(List<Map<String, Object?>> rows) => [
  for (final row in rows) {...row}..remove('user_id'),
];

const _synced = [
  'profiles',
  'trades',
  'service_types',
  'clients',
  'equipment',
  'appointments',
  'visits',
  'visit_items',
  'devices',
  'reminders',
];

void main() {
  late SupabaseClient admin;
  late String u;
  late String v;
  late String uEmail;
  late String vEmail;
  late _Phone a;
  late _Phone b;
  late _Phone w; // V's phone
  late _Phone c; // U's third phone, for the recreated service type's convergence

  // Shared between the ordered scenarios.
  late String clientId;
  late String equipmentId;
  late String appointmentId;
  late String visitId;
  late String reminderId;
  late String c2; // B's client, deleted on B, seen deleted on A
  late String c3; // a live client of U's for the recreated service type and isolation
  final results = <String, String>{};
  var started = false;

  setUpAll(() async {
    // One database per phone is the point here.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final missing = {
      'SUPABASE_URL': _url,
      'SUPABASE_PUBLISHABLE_KEY': _publishable,
      'SUPABASE_SERVICE_ROLE_KEY': _serviceRole,
      'DB_URL': _dbUrl,
    }.entries.where((define) => define.value.isEmpty).map((define) => define.key);
    if (missing.isNotEmpty) {
      fail(
        'Missing --dart-define ${missing.join(', ')}. Start the local stack '
        '(supabase start && supabase db reset) and run `melos run test:integration`.',
      );
    }
    HttpOverrides.global = null;
    _log.writeAsStringSync('round trip ${DateTime.now().toUtc()}\n');
    stdout.writeln('round trip log: ${_log.path}');
    admin = SupabaseClient(
      _url,
      _serviceRole,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final stamp = DateTime.now().millisecondsSinceEpoch;
    uEmail = 'u$stamp@example.com';
    vEmail = 'v$stamp@example.com';
    u = (await admin.auth.admin.createUser(
      AdminUserAttributes(email: uEmail, password: _password, emailConfirm: true),
    )).user!.id;
    v = (await admin.auth.admin.createUser(
      AdminUserAttributes(email: vEmail, password: _password, emailConfirm: true),
    )).user!.id;
    log('U=$u V=$v');
    a = _Phone('A', pushToken: 'fcm-token-A');
    b = _Phone('B', pushToken: 'fcm-token-B');
    w = _Phone('W', pushToken: 'fcm-token-W');
    c = _Phone('C', pushToken: 'fcm-token-C', debounce: const Duration(milliseconds: 300));
    for (final phone in [a, b, w, c]) {
      await phone.start();
    }
    started = true;
  });

  tearDownAll(() async {
    if (!started) return;
    log('\nRESULTS');
    results.forEach((k, value) => log('$k: $value'));
    for (final phone in [a, b, w, c]) {
      log('[${phone.name}] reporting errors: ${phone.reporting.errors}');
      log('[${phone.name}] reporting logs: ${phone.reporting.logs}');
      await phone.dispose();
    }
    await admin.dispose();
    if (results.values.any((result) => result.startsWith('FAIL'))) {
      stdout.writeln(_log.readAsStringSync());
    }
  });

  void record(String name, Object? error) {
    results[name] = error == null ? 'PASS' : 'FAIL $error';
  }

  Future<void> scenario(String name, Future<void> Function() body) async {
    log('\n===== $name');
    try {
      await body();
      record(name, null);
    } on Object catch (err) {
      record(name, err);
      rethrow;
    }
  }

  test('1 A creates and pushes', () async {
    await scenario('1', () async {
      await a.signIn(uEmail, u);
      expect(await a.settle(), isEmpty, reason: 'A outbox after first sync');
      expect(a.sync.status.lastError, isNull);
      // As the first-run screen does after the first pull, then pushed.
      await a.catalog.ensureDefaults();
      expect(await a.settle(), isEmpty, reason: 'A outbox after the catalogue');
      final types = await a.rows('service_types');
      expect(types, hasLength(ServiceTypeTemplate.values.length));

      final inspection =
          types.firstWhere(
                (t) => t['template_key'] == 'chimney_inspection',
              )['id']!
              as String;
      var client = await a.clients.saveClient(
        name: 'Jan Kowalski',
        phone: '+48 601 234 567',
        addressLine: 'ul. Testowa 1',
        town: 'Warszawa',
        postalCode: '00-001',
        note: 'Kod do bramy 1234',
      );
      clientId = client.id;
      await a.clients.locateClients();
      client = await a.clients.getClient(clientId);
      expect(client.lat, isNotNull);
      await a.clientsRepo.upsert(
        client.copyWith(contactId: const Optional('contact-42'), updatedAt: DateTime.timestamp()),
      );
      final eq = await a.equipment.saveEquipment(
        clientId: clientId,
        serviceTypeId: inspection,
        label: 'Komin kuchenny',
        count: 2,
        note: 'Wejście od podwórza',
      );
      equipmentId = eq.id;
      final appt = await a.appointments.book(
        clientId: clientId,
        startsAt: DateTime.utc(2027, 1, 15, 9, 30),
        isTimeFixed: true,
      );
      appointmentId = appt.id;
      await a.appointmentsRepo.upsert(
        appt.copyWith(
          note: const Optional('Zadzwonić przed'),
          routePosition: const Optional(1),
          updatedAt: DateTime.timestamp(),
        ),
      );
      final visit = await a.visits.saveVisit(
        clientId: clientId,
        doneAt: DateTime.utc(2026, 11, 20),
        equipmentIds: {equipmentId},
        priceGrosze: 15050,
        note: 'Wymiana wkładu',
        appointmentId: appointmentId,
      );
      visitId = visit.id;
      reminderId = _v4();
      final now = DateTime.timestamp();
      await a.remindersRepo.upsert(
        Reminder(
          id: reminderId,
          clientId: clientId,
          kind: ReminderKind.manual,
          sendAt: DateTime.utc(2027, 1, 10, 8),
          phone: '+48601234567',
          body: 'Dzień dobry, przypominamy o przeglądzie.',
          equipmentId: equipmentId,
          appointmentId: appointmentId,
          dueOn: DateTime.utc(2027, 11, 20),
          offsetDays: 7,
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(await a.settle(), isEmpty, reason: 'A outbox after the push');
      expect(a.sync.status.lastError, isNull);
      final push = a.lastPush().json;
      expect(push['rejected'], isEmpty, reason: 'push: ${a.lastPush()}');
      expect(push['stale'], isEmpty, reason: 'push: ${a.lastPush()}');

      // Ciphertext on the server: every bytea column is a pgp packet, no plaintext.
      final cipher = await psql('''
        select string_agg(format('%s.%s', tbl, col), ',') from (
          select 'clients' tbl, c.col, c.val from public.clients t,
            lateral (values ('name', t.name), ('phone', t.phone), ('address_line', t.address_line),
              ('town', t.town), ('postal_code', t.postal_code), ('lat', t.lat), ('lng', t.lng),
              ('note', t.note), ('contact_id', t.contact_id)) c(col, val) where t.id = '$clientId'
          union all select 'equipment', c.col, c.val from public.equipment t,
            lateral (values ('label', t.label), ('note', t.note)) c(col, val) where t.id = '$equipmentId'
          union all select 'visits', 'note', note from public.visits where id = '$visitId'
          union all select 'appointments', 'note', note from public.appointments where id = '$appointmentId'
          union all select 'reminders', c.col, c.val from public.reminders t,
            lateral (values ('phone', t.phone), ('body', t.body)) c(col, val) where t.id = '$reminderId'
        ) x where val is null or get_byte(val, 0) not in (195, 140)
          or position(convert_to('Kowalski', 'UTF8') in val) > 0
          or position(convert_to('601234567', 'UTF8') in val) > 0
          or position(convert_to('52.2297', 'UTF8') in val) > 0''');
      expect(cipher, isEmpty, reason: 'columns not ciphertext: $cipher');
      log(
        'ciphertext sample: ${await psql("select encode(substring(name from 1 for 24), 'hex') from public.clients where id = '$clientId'")}',
      );
    });
  });

  test('2 B pulls from scratch', () async {
    await scenario('2', () async {
      await b.signIn(uEmail, u);
      expect(await b.settle(), isEmpty);
      expect(b.sync.status.lastError, isNull);
      final firstPull = b.http.exchanges.firstWhere((e) => e.function == 'sync_pull');
      expect(firstPull.requestJson, {'since': null});
      expect(b.reporting.errors, isEmpty, reason: 'skipped rows on B');
      // A gets B's device row (and anything else) so the dumps match.
      await a.settle();
      final diffs = <String>[];
      for (final table in _synced) {
        final key = table == 'profiles' ? 'user_id' : 'id';
        final ra = _comparable(await a.rows(table, orderBy: key));
        final rb = _comparable(await b.rows(table, orderBy: key));
        if (jsonEncode(ra) != jsonEncode(rb)) {
          diffs.add('$table\n  A: ${jsonEncode(ra)}\n  B: ${jsonEncode(rb)}');
        }
      }
      // user_id locally: written rows vs pulled rows.
      for (final table in _synced.skip(1)) {
        final ua = (await a.rows(table)).map((r) => r['user_id']).toSet();
        final ub = (await b.rows(table)).map((r) => r['user_id']).toSet();
        log('user_id $table: A $ua  B $ub');
      }
      for (final d in diffs) {
        log('DIFF $d');
      }
      expect(diffs, isEmpty);

      // v5 ids of the catalogue and the visit item, checked by Postgres.
      for (final table in ['trades', 'service_types']) {
        for (final row in await b.rows(table)) {
          final key = row['template_key'] as String?;
          if (key != null) expect(row['id'], await v5(u, key), reason: '$table $key');
        }
      }
      final item = (await b.rows('visit_items')).single;
      expect(item['id'], await v5(visitId, equipmentId));

      // A second seeding adds nothing.
      final counts = [
        (await b.rows('trades')).length,
        (await b.rows('service_types')).length,
      ];
      await b.catalog.ensureDefaults();
      await b.catalog.copyDefaults(TradeTemplate.values);
      expect([(await b.rows('trades')).length, (await b.rows('service_types')).length], counts);
      expect(await b.outbox(), isEmpty, reason: 'second seeding queued writes');
      expect(
        await psql("select count(*) from public.service_types where user_id = '$u'"),
        '${ServiceTypeTemplate.values.length}',
      );
    });
  });

  test('8a V signs in on its own phone and pulls only its own rows', () async {
    await scenario('8a', () async {
      await w.signIn(vEmail, v);
      expect(await w.settle(), isEmpty);
      await w.catalog.ensureDefaults();
      expect(await w.settle(), isEmpty, reason: 'W outbox after the catalogue');
      final pull = w.http.exchanges.firstWhere((e) => e.function == 'sync_pull');
      expect(pull.response.contains(u), isFalse, reason: 'U id in V pull: ${pull.response}');
      expect(pull.response.contains('Kowalski'), isFalse);
      for (final table in _synced.skip(1)) {
        for (final row in await w.rows(table)) {
          expect(row['user_id'], anyOf(isNull, v), reason: '$table $row');
        }
      }
    });
  });

  test('3 last write wins', () async {
    await scenario('3', () async {
      final base = await a.clients.getClient(clientId);
      // A edits first (older), B later (newer). B syncs first, so A's push loses.
      await a.clients.saveClient(
        id: clientId,
        name: base.name,
        phone: base.phone,
        addressLine: base.addressLine,
        town: base.town,
        postalCode: base.postalCode,
        note: 'Edycja A',
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final bEdit = await b.clients.saveClient(
        id: clientId,
        name: base.name,
        phone: base.phone,
        addressLine: base.addressLine,
        town: base.town,
        postalCode: base.postalCode,
        note: 'Edycja B',
      );
      expect(await b.settle(), isEmpty);
      expect(await a.settle(), isEmpty);
      final push = a.lastPush();
      final stale = (push.json['stale'] as Map)['clients'] as List?;
      expect(stale, isNotNull, reason: 'no stale for A: $push');
      expect((stale!.single as Map)['note'], 'Edycja B');
      expect(await a.outbox(), isEmpty);
      final ca = await a.row('clients', clientId);
      final cb = await b.row('clients', clientId);
      expect(ca!['note'], 'Edycja B');
      expect(ca['updated_at'], cb!['updated_at']);
      expect(
        DateTime.parse(ca['updated_at']! as String),
        bEdit.updatedAt,
      );
    });
  });

  test('4 soft delete', () async {
    await scenario('4', () async {
      // B's own client, deleted on B: A sees it deleted.
      final second = await b.clients.saveClient(name: 'Anna Nowak');
      c2 = second.id;
      expect(await b.settle(), isEmpty);
      await b.clients.deleteClient(c2);
      expect(await b.settle(), isEmpty);
      // A live client for the recreated service type and isolation.
      final third = await a.clients.saveClient(name: 'Piotr Zieliński', town: 'Kraków');
      c3 = third.id;
      final inspection =
          (await a.rows('service_types')).firstWhere(
                (t) => t['template_key'] == 'chimney_inspection',
              )['id']!
              as String;
      await a.equipment.saveEquipment(clientId: c3, serviceTypeId: inspection);

      await a.clients.deleteClient(clientId);
      expect(await a.settle(), isEmpty);
      expect(await b.settle(), isEmpty);
      final ca = await a.row('clients', clientId);
      final cb = await b.row('clients', clientId);
      expect(cb!['deleted_at'], isNotNull);
      expect(cb['deleted_at'], ca!['deleted_at']);
      expect((await a.row('clients', c2))?['deleted_at'], isNotNull);
    });
  });

  test('5 purge', () async {
    await scenario('5', () async {
      await ageDeletion('clients', clientId);
      await psql('select public.purge_deleted()');
      final tomb = await psql(
        "select string_agg(entity || ':' || id, ' ' order by entity) from public.tombstones where user_id = '$u'",
      );
      log('tombstones: $tomb');
      for (final id in [clientId, equipmentId, appointmentId, visitId, reminderId]) {
        expect(tomb, contains(id));
      }
      final itemId = await v5(visitId, equipmentId);
      expect(tomb, contains(itemId));

      // B pulls the purge.
      expect(await b.settle(), isEmpty);
      final purged = b.lastPull().json['purged'] as Map<String, dynamic>;
      expect(purged['clients'], [clientId]);
      for (final (table, id) in [
        ('clients', clientId),
        ('equipment', equipmentId),
        ('appointments', appointmentId),
        ('visits', visitId),
        ('visit_items', itemId),
        ('reminders', reminderId),
      ]) {
        expect(await b.row(table, id), isNull, reason: 'B still holds $table $id');
      }
      expect(await b.outbox(), isEmpty);

      // A, which never pulled since, pushes an edit of the purged client.
      await a.clients.restoreClient(clientId);
      final pullsBefore = a.http.exchanges.length;
      await a.sync.sync();
      final push = a.http.exchanges.skip(pullsBefore).firstWhere((e) => e.function == 'sync_push');
      expect((push.json['purged'] as Map)['clients'], [clientId], reason: '$push');
      expect(push.json['stale'], isEmpty);
      expect(push.json['rejected'], isEmpty);
      expect(await a.settle(), isEmpty);
      for (final (table, id) in [
        ('clients', clientId),
        ('equipment', equipmentId),
        ('appointments', appointmentId),
        ('visits', visitId),
        ('visit_items', itemId),
        ('reminders', reminderId),
      ]) {
        expect(await a.row(table, id), isNull, reason: 'A still holds $table $id');
      }
    });
  });

  test('6 equipment created offline on a purged service type', () async {
    await scenario('6', () async {
      expect(await b.settle(), isEmpty); // B holds C3
      final t = (await a.rows('service_types')).firstWhere(
        (r) => r['template_key'] == 'boiler_service',
      );
      final tId = t['id']! as String;
      // C, a third phone of U's, holds T and C3, then goes offline too.
      await c.signIn(uEmail, u);
      expect(await c.settle(), isEmpty);
      c.http.offline = true;
      final ec = await c.equipment.saveEquipment(
        clientId: c3,
        serviceTypeId: tId,
        label: 'Kocioł C',
      );
      // B, offline, puts equipment on T.
      b.http.offline = true;
      final eb = await b.equipment.saveEquipment(
        clientId: c3,
        serviceTypeId: tId,
        label: 'Kocioł gazowy',
      );
      // A deletes T (no service path: the repository, as the app would).
      final type = (await a.serviceTypesRepo.find(tId))!;
      final now = DateTime.timestamp();
      await a.serviceTypesRepo.upsert(type.copyWith(updatedAt: now, deletedAt: Optional(now)));
      expect(await a.settle(), isEmpty);
      await ageDeletion('service_types', tId);
      await psql('select public.purge_deleted()');
      expect(await psql("select count(*) from public.service_types where id = '$tId'"), '0');
      expect(await psql("select entity from public.tombstones where id = '$tId'"), 'service_types');

      b.http.offline = false;
      final before = b.http.exchanges.length;
      await b.sync.sync();
      for (final e in b.http.exchanges.skip(before)) {
        log('recreate, first run: $e');
      }
      expect(await b.settle(), isEmpty, reason: 'B outbox after the recreate');
      expect(b.sync.status.lastError, isNull);
      final copyId = await v5(tId, 'recreated');
      final copy = await b.row('service_types', copyId);
      expect(copy, isNotNull, reason: 'no recreated type on B');
      expect(copy!['deleted_at'], isNull);
      expect(copy['template_key'], isNull);
      expect(
        copy['name'],
        ServiceTypeTemplate.boilerService.localizedName(lookupAppLocalizations(const Locale('pl'))),
      );
      expect(copy['cycle_months'], t['cycle_months']);
      expect((await b.row('equipment', eb.id))!['service_type_id'], copyId);
      expect(await b.row('service_types', tId), isNull);
      final lastPush = b.lastPush().json;
      expect(lastPush['rejected'], isEmpty, reason: '${b.lastPush()}');
      expect(
        await psql("select service_type_id from public.equipment where id = '${eb.id}'"),
        copyId,
      );
      expect(
        await psql(
          "select template_key is null and deleted_at is null from public.service_types where id = '$copyId'",
        ),
        't',
      );

      expect(await a.settle(), isEmpty);
      expect(await a.row('service_types', copyId), isNotNull);
      expect((await a.row('equipment', eb.id))?['service_type_id'], copyId);
      expect(await a.row('service_types', tId), isNull);
      expect(a.reporting.errors, isEmpty);
      expect(b.reporting.errors, isEmpty);

      // C recreates the same type: it converges on B's copy.
      c.http.offline = false;
      final cBefore = c.http.exchanges.length;
      // One sync; the re-run that sends the re-pointed row is the app's own.
      await c.sync.sync();
      await c.drain();
      for (final e in c.http.exchanges.skip(cBefore)) {
        log('recreate, C: $e');
      }
      expect(c.sync.status.lastError, isNull);
      expect((await c.row('equipment', ec.id))?['service_type_id'], copyId);
      expect(await c.row('service_types', tId), isNull);
      expect(
        await psql(
          "select count(*) from public.service_types where user_id = '$u' and template_key is null",
        ),
        '1',
      );
      expect(
        await psql("select service_type_id from public.equipment where id = '${ec.id}'"),
        copyId,
      );
      expect(c.reporting.errors, isEmpty);
      log('copy on server: ${await serverRows('service_types', "id = '$copyId'")}');
    });
  });

  test('10 reminder the server sent comes back stale', () async {
    await scenario('10', () async {
      final id = _v4();
      final now = DateTime.timestamp();
      await a.remindersRepo.upsert(
        Reminder(
          id: id,
          clientId: c3,
          kind: ReminderKind.manual,
          sendAt: DateTime.utc(2027, 2, 1, 8),
          phone: '+48601234567',
          body: 'Przypomnienie',
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(await a.settle(), isEmpty);
      expect(await b.settle(), isEmpty);
      expect(await b.remindersRepo.find(id), isNotNull);
      await psql(
        "update public.reminders set status = 'sent', sent_at = now(), provider_message_id = 'msg-1', "
        "updated_at = now() where id = '$id'",
      );
      final local = (await b.remindersRepo.find(id))!;
      await b.remindersRepo.upsert(
        local.copyWith(status: ReminderStatus.cancelled, updatedAt: DateTime.timestamp()),
      );
      final before = b.http.exchanges.length;
      await b.sync.sync();
      final push = b.http.exchanges.skip(before).firstWhere((e) => e.function == 'sync_push');
      log('reminder stale: $push');
      final stale = (push.json['stale'] as Map)['reminders'] as List?;
      expect(stale, isNotNull, reason: '$push');
      expect((stale!.single as Map)['status'], 'sent');
      expect((stale.single as Map)['phone'], '+48601234567');
      expect(await b.outbox(), isEmpty);
      final after = (await b.remindersRepo.find(id))!;
      expect(after.status, ReminderStatus.sent);
      expect(after.providerMessageId, 'msg-1');
      expect(after.sentAt, isNotNull);
      expect(b.reporting.errors, isEmpty);
    });
  });

  // Scenario 11 (a server profile change reaches the planner) returns once #42 merges.

  test('12 a purged appointment clears a pending visit link', () async {
    await scenario('12', () async {
      // Booked here: scenario 11's booking is out until #42.
      final p = await a.appointments.book(clientId: c3, startsAt: DateTime.utc(2027, 3, 1, 10));
      final visit = await a.visits.saveVisit(
        clientId: c3,
        doneAt: DateTime.utc(2026, 12),
        equipmentIds: const {},
        appointmentId: p.id,
      );
      expect(await a.settle(), isEmpty);
      expect(await b.settle(), isEmpty);
      expect(await c.settle(), isEmpty);
      final pNow = (await a.appointmentsRepo.find(p.id))!;
      final now = DateTime.timestamp();
      await a.appointmentsRepo.upsert(pNow.copyWith(updatedAt: now, deletedAt: Optional(now)));
      expect(await a.settle(), isEmpty);
      // C, offline, edits the visit; its pending payload still names P.
      c.http.offline = true;
      final vc = (await c.visitsRepo.find(visit.id))!;
      await c.visitsRepo.upsert(
        vc.copyWith(note: const Optional('Edycja B po'), updatedAt: DateTime.timestamp()),
      );
      await ageDeletion('appointments', p.id);
      await psql('select public.purge_deleted()');
      expect(
        await psql("select appointment_id is null from public.visits where id = '${visit.id}'"),
        't',
      );
      c.http.offline = false;
      final before = c.http.exchanges.length;
      await c.sync.sync();
      await c.drain();
      for (final e in c.http.exchanges.skip(before).where((e) => e.function == 'sync_push')) {
        log('set-null C: $e');
      }
      expect(c.lastPush().json['rejected'], isEmpty, reason: '${c.lastPush()}');
      expect((await c.row('visits', visit.id))!['appointment_id'], isNull);
      expect(await c.row('appointments', p.id), isNull);
      expect(c.reporting.errors, isEmpty);
      expect(await b.settle(), isEmpty);
      expect((await b.row('visits', visit.id))!['note'], 'Edycja B po');
      expect(
        await psql(
          """
          select set_config('request.jwt.claims', '{"sub":"$u","role":"authenticated"}', true);
          select public.pii_decrypt(note) from public.visits where id = '${visit.id}';""",
        ).then((out) => out.split('\n').last),
        'Edycja B po',
      );
      expect(await a.settle(), isEmpty);
      expect((await a.row('visits', visit.id))!['note'], 'Edycja B po');
      expect((await a.row('visits', visit.id))!['appointment_id'], isNull);
      expect(await a.row('appointments', p.id), isNull);
      expect(b.reporting.errors, isEmpty);
      expect(a.reporting.errors, isEmpty);
    });
  });

  test('13 offline and server failures', () async {
    await scenario('13', () async {
      final c = await b.clients.getClient(c3);
      await b.clients.saveClient(id: c3, name: c.name, town: c.town, note: 'offline edit');
      b.http.offline = true;
      await b.sync.sync();
      expect(b.sync.status.lastError, SyncFailure.offline);
      final pending = await b.outbox();
      log('B outbox while offline: $pending');
      // A push with no answer records nothing on the row.
      expect(pending.single['last_error'], isNull);
      b.http.offline = false;
      expect(await b.settle(), isEmpty);
      expect(b.sync.status.lastError, isNull);
    });
  });

  test('7 devices', () async {
    await scenario('7', () async {
      for (final phone in [a, b]) {
        await phone.settle();
        final deviceId = await phone.state(SyncStateKey.deviceId);
        expect(deviceId, isNotNull, reason: '${phone.name} minted no device id');
        final id = await v5(u, deviceId!);
        final server = await serverRows('devices', "id = '$id'");
        expect(server, hasLength(1), reason: '${phone.name} device $id not on the server');
        expect(server.single['user_id'], u);
        expect(server.single['push_token'], 'fcm-token-${phone.name}');
        expect(server.single['platform'], 'android');
      }
      log('devices of U: ${await serverRows('devices', "user_id = '$u'")}');
    });
  });

  test('8b isolation: V pushes U ids', () async {
    await scenario('8b', () async {
      final now = DateTime.timestamp();
      // A live, never-deleted row of U's.
      await w.clientsRepo.upsert(
        Client(id: c3, name: 'Intruz', createdAt: now, updatedAt: now.add(const Duration(days: 1))),
      );
      final typeOfV = (await w.rows('service_types')).first['id']! as String;
      final eqId = _v4();
      await w.equipmentRepo.upsert(
        Equipment(
          id: eqId,
          clientId: c3,
          serviceTypeId: typeOfV,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final before = w.http.exchanges.length;
      await w.sync.sync();
      final push = w.http.exchanges.skip(before).firstWhere((e) => e.function == 'sync_push');
      final pull = w.http.exchanges.skip(before).firstWhere((e) => e.function == 'sync_pull');
      log('isolation push: $push');
      expect(push.json['stale'], isEmpty);
      expect(push.response.contains('Zieliński'), isFalse);
      expect(push.response.contains('Kraków'), isFalse);
      final rejected = push.json['rejected'] as Map<String, dynamic>;
      Map<String, dynamic> only(String table) =>
          (rejected[table] as List<dynamic>).single as Map<String, dynamic>;
      expect(only('clients')['id'], c3);
      expect(only('clients')['code'], '23505');
      expect(only('equipment')['code'], '23503');
      // U's purges (5, 6) happened after V's first pull: none of them reach V.
      expect(pull.json['purged'], isEmpty, reason: '$pull');
      expect(pull.response.contains(u), isFalse);
      expect(
        await psql(
          "select name is not null from public.clients where id = '$c3' and user_id = '$u'",
        ),
        't',
      );
      expect(await psql("select count(*) from public.clients where user_id = '$v'"), '0');
    });
  });

  test('9a account switch with unsent changes (A)', () async {
    await scenario('9a', () async {
      final deviceId = (await a.state(SyncStateKey.deviceId))!;
      final c = await a.clients.getClient(c3);
      await a.clients.saveClient(id: c3, name: c.name, town: c.town, note: 'niewysłane');
      expect(await a.outbox(), isNotEmpty);
      await a.signOut();
      await a.signIn(vEmail, v);
      await a.sync.sync();
      expect(a.sync.status.lastError, SyncFailure.otherAccount);
      expect(await a.row('clients', c3), isNotNull, reason: 'U rows wiped without consent');
      expect(
        a.http.exchanges.where(
          (e) => e.function == 'sync_push' && e.request.contains('niewysłane'),
        ),
        isEmpty,
        reason: "U's change pushed into V",
      );
      await a.sync.wipeOtherAccount();
      expect(a.sync.status.lastError, isNull);
      expect(await a.row('clients', c3), isNull);
      for (final table in _synced.skip(1)) {
        for (final row in await a.rows(table)) {
          expect(row['user_id'], anyOf(isNull, v), reason: '$table $row');
        }
      }
      expect((await a.rows('profiles', orderBy: 'user_id')).single['user_id'], v);
      expect(a.sync.isRestored, isTrue);
      expect(await a.state(SyncStateKey.userId), v);
      // The wipe keeps the device id, and V's row follows V's first pull.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await a.settle();
      log('A after switch: local devices ${await a.rows('devices')}');
      expect(await a.state(SyncStateKey.deviceId), deviceId);
      expect(
        await serverRows('devices', "id = '${await v5(v, deviceId)}'"),
        hasLength(1),
        reason: "V's devices row from A never reached the server",
      );
      log('U devices after A switched: ${await serverRows('devices', "user_id = '$u'")}');
    });
  });

  test('9b account switch with nothing unsent (B)', () async {
    await scenario('9b', () async {
      final deviceId = (await b.state(SyncStateKey.deviceId))!;
      expect(await b.settle(), isEmpty);
      await b.signOut();
      await b.signIn(vEmail, v);
      await b.settle();
      expect(b.sync.status.lastError, isNull);
      for (final table in _synced.skip(1)) {
        for (final row in await b.rows(table)) {
          expect(row['user_id'], anyOf(isNull, v), reason: '$table $row');
        }
      }
      expect(await b.row('clients', c3), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await b.settle();
      log('B after switch: local devices ${await b.rows('devices')}');
      expect(await b.state(SyncStateKey.deviceId), deviceId);
      expect(
        await serverRows('devices', "id = '${await v5(v, deviceId)}'"),
        hasLength(1),
        reason: "V's devices row from B never reached the server",
      );
    });
  });

  test('9c U returns to B: one devices row per phone and account', () async {
    await scenario('9c', () async {
      final before = await serverRows(
        'devices',
        "user_id = '$u' and push_token = 'fcm-token-B' and deleted_at is null",
      );
      log('U rows with B token before: $before');
      await b.signOut();
      await b.signIn(uEmail, u);
      await b.settle();
      expect(b.sync.status.lastError, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await b.settle();
      final after = await serverRows(
        'devices',
        "user_id = '$u' and push_token = 'fcm-token-B' and deleted_at is null",
      );
      log('U rows with B token after: $after');
      expect(after, hasLength(1), reason: 'live U rows for one phone and token: $after');
    });
  });

  /// A new account and two phones of it, both signed in and past their first
  /// pull, so both may copy the defaults.
  Future<(String, _Phone, _Phone)> twoNewPhones(String tag) async {
    final email = '$tag-${DateTime.now().millisecondsSinceEpoch}@example.com';
    final userId = (await admin.auth.admin.createUser(
      AdminUserAttributes(email: email, password: _password, emailConfirm: true),
    )).user!.id;
    final phones = [_Phone('$tag-1'), _Phone('$tag-2')];
    for (final phone in phones) {
      addTearDown(phone.dispose);
      await phone.start();
      await phone.signIn(email, userId);
      expect(await phone.settle(), isEmpty, reason: '${phone.name} first sync');
    }
    return (userId, phones.first, phones.last);
  }

  test('S102 a late copy of the defaults keeps an edit made on another phone', () async {
    await scenario('S102', () async {
      final (userId, first, second) = await twoNewPhones('s102');
      second.http.offline = true;
      await first.catalog.copyDefaults(TradeTemplate.values);
      final id = await v5(userId, 'chimney_inspection');
      final type = (await first.serviceTypesRepo.find(id))!;
      final cycle = type.cycleMonths + 1;
      await first.catalog.saveServiceType(
        id: id,
        tradeId: type.tradeId!,
        name: '',
        cycleMonths: cycle,
      );
      expect(await first.settle(), isEmpty, reason: 'first outbox');

      second.http.offline = false;
      await second.catalog.copyDefaults(TradeTemplate.values);
      expect(await second.settle(), isEmpty, reason: 'second outbox');
      expect(await first.settle(), isEmpty, reason: 'first outbox, last');

      for (final phone in [first, second]) {
        expect((await phone.row('service_types', id))!['cycle_months'], cycle, reason: phone.name);
        expect(phone.sync.status.lastError, isNull, reason: phone.name);
        expect(phone.reporting.errors, isEmpty, reason: phone.name);
      }
      expect(
        await psql("select cycle_months from public.service_types where id = '$id'"),
        '$cycle',
      );
    });
  });

  test('S103 two unedited copies of the defaults converge', () async {
    await scenario('S103', () async {
      final (userId, first, second) = await twoNewPhones('s103');
      await first.catalog.copyDefaults(TradeTemplate.values);
      expect(await first.settle(), isEmpty, reason: 'first outbox');
      await second.catalog.copyDefaults(TradeTemplate.values);
      expect(await second.settle(), isEmpty, reason: 'second outbox');
      expect(await first.settle(), isEmpty, reason: 'first outbox, last');

      for (final (table, count) in [
        ('trades', TradeTemplate.values.length),
        ('service_types', ServiceTypeTemplate.values.length),
      ]) {
        // Without created_at: an equal updated_at is neither written nor
        // applied, so each phone keeps the time of its own copy.
        List<Map<String, Object?>> withoutCreatedAt(List<Map<String, Object?>> rows) => [
          for (final row in _comparable(rows)) row..remove('created_at'),
        ];
        final rows = withoutCreatedAt(await first.rows(table));
        expect(rows, hasLength(count), reason: table);
        expect(withoutCreatedAt(await second.rows(table)), rows, reason: table);
        expect(await serverRows(table, "user_id = '$userId'"), hasLength(count), reason: table);
      }
      for (final phone in [first, second]) {
        expect(phone.sync.status.lastError, isNull, reason: phone.name);
        expect(phone.reporting.errors, isEmpty, reason: phone.name);
      }
    });
  });

  test('enum spellings vs check constraints', () async {
    final enums = <String, List<Enum>>{
      'appointments.status': AppointmentStatus.values,
      'reminders.kind': ReminderKind.values,
      'reminders.status': ReminderStatus.values,
      'profiles.route_mode': RouteMode.values,
      'devices.platform': DevicePlatform.values,
      'devices.push_provider': PushProvider.values,
    };
    final out = <String>[];
    for (final MapEntry(key: column, value: values) in enums.entries) {
      final [table, name] = column.split('.');
      final def = await psql(
        "select string_agg(pg_get_constraintdef(oid), ' ') from pg_constraint "
        "where conrelid = 'public.$table'::regclass and contype = 'c' "
        "and pg_get_constraintdef(oid) like '%$name %'",
      );
      final server = RegExp("'([a-z_]+)'::text").allMatches(def).map((m) => m[1]!).toSet();
      final app = values.map(enumToSql).toSet();
      out.add('$column app $app server $server');
      expect(app, server, reason: column);
    }
    log('enums:\n${out.join('\n')}');
  });

  test('DTO keys vs a full pull', () async {
    final booking = await c.appointments.book(clientId: c3, startsAt: DateTime.utc(2027, 5, 1, 10));
    await c.appointments.setStatus(booking.id, AppointmentStatus.noShow);
    await c.settle();
    final body =
        (await c.supabase.rest.rpc<Object?>(
              'sync_pull',
              params: {'since': null},
            ))!
            as Map<String, dynamic>;
    final changes = body['changes'] as Map<String, dynamic>;
    final decoders = <String, Map<String, dynamic> Function(Map<String, dynamic>)>{
      'profiles': (j) => ProfileDto.fromJson(j).toJson(),
      'trades': (j) => TradeDto.fromJson(j).toJson(),
      'service_types': (j) => ServiceTypeDto.fromJson(j).toJson(),
      'clients': (j) => ClientDto.fromJson(j).toJson(),
      'equipment': (j) => EquipmentDto.fromJson(j).toJson(),
      'appointments': (j) => AppointmentDto.fromJson(j).toJson(),
      'visits': (j) => VisitDto.fromJson(j).toJson(),
      'visit_items': (j) => VisitItemDto.fromJson(j).toJson(),
      'devices': (j) => DeviceDto.fromJson(j).toJson(),
      'reminders': (j) => ReminderDto.fromJson(j).toJson(),
    };
    final diffs = <String>[];
    for (final table in _synced) {
      final rows = (changes[table] as List).cast<Map<String, dynamic>>();
      log('full pull $table: ${rows.length} rows');
      for (final row in rows) {
        final dto = decoders[table]!(row);
        final server = row.keys.toSet();
        final keys = dto.keys.toSet();
        if (!server.containsAll(keys) || !keys.containsAll(server)) {
          diffs.add(
            '$table: server-only ${server.difference(keys)}, dto-only ${keys.difference(server)}',
          );
        }
        for (final key in keys.intersection(server)) {
          final a = jsonEncode(row[key]);
          final b = jsonEncode(dto[key]);
          if (a != b) diffs.add('$table.$key: wire $a, dto $b');
        }
      }
    }
    final unique = diffs.toSet();
    log('DTO diffs (${unique.length}):\n${unique.join('\n')}');
    expect(unique.where((d) => d.contains('-only')), isEmpty);
  });

  test('DTO keys vs server columns', () async {
    final pull = w.lastPull().json;
    final out = <String>[];
    for (final table in _synced) {
      final columns = (await psql(
        "select string_agg(column_name || ':' || data_type || ':' || is_nullable, ',' order by column_name) "
        "from information_schema.columns where table_schema = 'public' and table_name = '$table'",
      )).split(',');
      out.add('$table: $columns');
    }
    log('server columns\n${out.join('\n')}');
    log('V first-pull tables: ${(pull['changes'] as Map?)?.keys}');
  });
}
