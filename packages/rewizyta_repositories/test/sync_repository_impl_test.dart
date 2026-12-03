import 'dart:convert';

import 'package:drift/native.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:test/test.dart';

import 'helpers/fixtures.dart';

/// A row as the server sends it: the DTO's JSON with the server's user id.
Map<String, dynamic> pulled(Map<String, dynamic> dto, {String? updatedAt}) =>
    jsonDecode(jsonEncode({...dto, 'user_id': 'u1', 'updated_at': ?updatedAt}))
        as Map<String, dynamic>;

Map<String, dynamic> clientJson({String id = 'c1', String name = 'Jan Kowalski', String? at}) =>
    pulled(
      ClientDto.fromDomain(client(id: id, name: name)).toJson(),
      updatedAt: at,
    );

void main() {
  late AppDatabase db;
  late SyncRepositoryImpl sync;
  late ClientsRepositoryImpl clients;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    sync = SyncRepositoryImpl(db);
    clients = ClientsRepositoryImpl(db);
  });

  tearDown(() => db.close());

  Future<void> queue(String entity, String id) => db
      .into(db.outbox)
      .insert(
        OutboxCompanion.insert(
          entity: entity,
          entityId: id,
          op: 'upsert',
          payload: '{"id":"$id"}',
          createdAt: t0,
        ),
      );

  group('pending', () {
    test('reads parents first, then by id, a page at a time', () async {
      await queue('reminders', 'r1');
      await queue('visit_items', 'i1');
      await queue('clients', 'c2');
      await queue('trades', 't1');
      await queue('clients', 'c1');
      await queue('profiles', 'u1');

      final first = await sync.pending(limit: 4);
      final second = await sync.pending(limit: 4, after: first.last);

      expect(first.map((e) => e.entityId), ['u1', 't1', 'c2', 'c1']);
      expect(second.map((e) => e.entityId), ['i1', 'r1']);
      expect(first.first.payload, {'id': 'u1'});
      expect(await sync.pending(limit: 4, after: second.last), isEmpty);
    });

    test('pages past an entry still pending, so a rejected row never starves the rest', () async {
      await queue('clients', 'c1');
      await queue('clients', 'c2');
      final rejected = (await sync.pending(limit: 1)).single;
      await sync.recordFailures({rejected.id: '23514: check violation'});

      final next = await sync.pending(limit: 1, after: rejected);

      expect(next.single.entityId, 'c2');
    });

    test('a table this build does not know goes last', () async {
      await queue('client_links', 'l1');
      await queue('reminders', 'r1');

      expect((await sync.pending(limit: 10)).map((e) => e.entity), ['reminders', 'client_links']);
    });
  });

  group('acknowledge', () {
    test('deletes by outbox id; a write made during the push stays queued', () async {
      await clients.upsert(client());
      final sent = await sync.pending(limit: 10);
      await clients.upsert(client(name: 'Jan Nowak'));

      await sync.acknowledge(sent.map((e) => e.id));

      final left = await sync.pending(limit: 10);
      expect(left.single.entityId, 'c1');
      expect(left.single.payload['name'], 'Jan Nowak');
    });

    test('an empty acknowledgement does nothing', () async {
      await queue('clients', 'c1');

      await sync.acknowledge([]);

      expect(await sync.pending(limit: 10), hasLength(1));
    });
  });

  test('recordFailures counts attempts and keeps the last message, the entry stays', () async {
    await queue('clients', 'c1');
    final id = (await sync.pending(limit: 1)).single.id;

    await sync.recordFailures({id: 'offline'});
    await sync.recordFailures({id: '23505: duplicate key'});

    final row = await db.select(db.outbox).getSingle();
    expect(row.attempts, 2);
    expect(row.lastError, '23505: duplicate key');
  });

  test('watchOutbox gives the count and a newest id that rises on every write', () async {
    final seen = <({int count, int? lastId})>[];
    final subscription = sync.watchOutbox().listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();

    await clients.upsert(client());
    await pumpEventQueue();
    await clients.upsert(client(name: 'Jan Nowak'));
    await pumpEventQueue();

    expect(seen.first, (count: 0, lastId: null));
    expect(seen.last.count, 1);
    expect(seen.last.lastId, greaterThan(seen[seen.length - 2].lastId!));
  });

  group('applyPulled', () {
    test('stores new rows with their user id and writes no outbox entry', () async {
      final skipped = (await sync.applyPulled({
        'clients': [clientJson()],
        'trades': [pulled(TradeDto.fromDomain(trade()).toJson())],
      })).skipped;

      expect(skipped, isEmpty);
      expect(await clients.find('c1'), client());
      expect((await db.select(db.clients).getSingle()).userId, 'u1');
      expect(await db.select(db.outbox).get(), isEmpty);
    });

    test('a newer remote row wins, an older or equal one loses', () async {
      await clients.upsert(client(name: 'Lokalny'));

      await sync.applyPulled({
        'clients': [clientJson(name: 'Starszy', at: '2026-09-28T09:59:59Z')],
      });
      expect((await clients.find('c1'))?.name, 'Lokalny');

      await sync.applyPulled({
        'clients': [clientJson(name: 'Ten sam', at: '2026-09-28T10:00:00.000000+00:00')],
      });
      expect((await clients.find('c1'))?.name, 'Lokalny');

      await sync.applyPulled({
        'clients': [clientJson(name: 'Nowszy', at: '2026-09-28T10:00:01Z')],
      });
      expect((await clients.find('c1'))?.name, 'Nowszy');
    });

    test('compares instants, not text, across 3- and 6-digit fractions', () async {
      // Stored as "…10:00:00.000Z"; as text it sorts after "…10:00:00.000001Z".
      await clients.upsert(client(name: 'Lokalny'));

      await sync.applyPulled({
        'clients': [
          clientJson(name: 'O mikrosekundę nowszy', at: '2026-09-28T10:00:00.000001+00:00'),
        ],
      });
      expect((await clients.find('c1'))?.name, 'O mikrosekundę nowszy');

      // Stored now as "…10:00:00.000001Z": a microsecond newer than this one.
      await sync.applyPulled({
        'clients': [clientJson(name: 'Starszy', at: '2026-09-28T10:00:00.000000+00:00')],
      });
      expect((await clients.find('c1'))?.name, 'O mikrosekundę nowszy');
    });

    test('names the equipment whose due dates the stored rows can move', () async {
      await clients.upsert(client());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType(id: 's2'));
      for (final (id, type) in [('e1', 's1'), ('e2', 's2'), ('e3', 's1')]) {
        await EquipmentRepositoryImpl(db).upsert(equipment(id: id, serviceTypeId: type));
      }
      await VisitsRepositoryImpl(db).upsert(visit());
      await VisitItemsRepositoryImpl(db).upsert(visitItem());
      const later = '2026-09-29T10:00:00Z';

      final applied = await sync.applyPulled({
        'visits': [pulled(VisitDto.fromDomain(visit()).toJson(), updatedAt: later)],
        'service_types': [
          pulled(ServiceTypeDto.fromDomain(serviceType(id: 's2')).toJson(), updatedAt: later),
        ],
        'equipment': [
          pulled(EquipmentDto.fromDomain(equipment(id: 'e4')).toJson()),
          // Older than the local copy: not stored, so not named.
          pulled(
            EquipmentDto.fromDomain(equipment(id: 'e3')).toJson(),
            updatedAt: '2026-01-01T00:00:00Z',
          ),
        ],
      });

      expect(applied.equipmentIds, {'e1', 'e2', 'e4'});
    });

    test('names the equipment of a newer visit item', () async {
      await clients.upsert(client());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType());
      await EquipmentRepositoryImpl(db).upsert(equipment());
      await EquipmentRepositoryImpl(db).upsert(equipment(id: 'e2'));
      await VisitsRepositoryImpl(db).upsert(visit());
      await VisitItemsRepositoryImpl(db).upsert(visitItem());

      final applied = await sync.applyPulled({
        'visit_items': [
          pulled(
            VisitItemDto.fromDomain(visitItem(id: 'i2', equipmentId: 'e2')).toJson(),
            updatedAt: '2026-09-29T10:00:00Z',
          ),
        ],
      });

      expect(applied.equipmentIds, {'e2'});
    });

    test('leaves out the equipment of a skipped visit: its cache stays as pulled', () async {
      await clients.upsert(client());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType());
      await EquipmentRepositoryImpl(db).upsert(equipment());
      await VisitsRepositoryImpl(db).upsert(visit());
      await VisitItemsRepositoryImpl(db).upsert(visitItem());
      const later = '2026-09-29T10:00:00Z';
      // A newer build booked the visit's appointment with a status this one
      // does not know: the appointment is skipped and the visit with it.
      final appointmentJson = pulled(
        AppointmentDto.fromDomain(appointment()).toJson()..['status'] = 'rescheduled',
      );

      final applied = await sync.applyPulled({
        'appointments': [appointmentJson],
        'visits': [
          pulled(VisitDto.fromDomain(visit(appointmentId: 'a1')).toJson(), updatedAt: later),
        ],
        'equipment': [pulled(EquipmentDto.fromDomain(equipment()).toJson(), updatedAt: later)],
      });

      expect(
        applied.skipped.map((row) => (row.table, row.id)),
        unorderedEquals([('appointments', 'a1'), ('visits', 'v1')]),
      );
      expect(
        (await db.select(db.equipmentTable).getSingle()).updatedAt,
        DateTime.utc(2026, 9, 29, 10),
      );
      expect(applied.equipmentIds, isEmpty);
      expect(applied.incompleteEquipmentIds, {'e1'});
    });

    test('leaves out the equipment of a skipped visit item', () async {
      await clients.upsert(client());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType());
      await EquipmentRepositoryImpl(db).upsert(equipment());
      await VisitsRepositoryImpl(db).upsert(visit());

      final applied = await sync.applyPulled({
        'visit_items': [
          pulled(VisitItemDto.fromDomain(visitItem()).toJson())..remove('created_at'),
        ],
        'equipment': [
          pulled(EquipmentDto.fromDomain(equipment()).toJson(), updatedAt: '2026-09-29T10:00:00Z'),
        ],
      });

      expect(applied.skipped.single.id, 'i1');
      expect(applied.equipmentIds, isEmpty);
      expect(applied.incompleteEquipmentIds, {'e1'});
    });

    test('compares every row past the 500-key lookup chunk', () async {
      final ids = [for (var i = 0; i < 501; i++) 'c$i'];
      await sync.applyPulled({
        'clients': [for (final id in ids) clientJson(id: id, at: '2026-09-29T10:00:00Z')],
      });

      await sync.applyPulled({
        'clients': [
          for (final id in ids)
            clientJson(
              id: id,
              name: 'Zmieniony',
              // Only the row in the second chunk is older than the local copy.
              at: id == 'c500' ? '2026-09-28T10:00:00Z' : '2026-09-30T10:00:00Z',
            ),
        ],
      });

      final names = {for (final row in await db.select(db.clients).get()) row.id: row.name};
      expect(names['c500'], 'Jan Kowalski');
      expect(names['c499'], 'Zmieniony');
      expect(names['c0'], 'Zmieniony');
    });

    test('an update keeps the children: an upsert, not a replace', () async {
      await clients.upsert(client());
      await ServiceTypesRepositoryImpl(db).upsert(serviceType());
      await EquipmentRepositoryImpl(db).upsert(equipment());

      await sync.applyPulled({
        'clients': [clientJson(name: 'Jan Nowak', at: '2026-09-29T10:00:00Z')],
      });

      expect((await clients.find('c1'))?.name, 'Jan Nowak');
      expect(await EquipmentRepositoryImpl(db).find('e1'), isNotNull);
    });

    test('skips a row with an unknown enum value or a missing field, stores the rest', () async {
      final skipped = (await sync.applyPulled({
        'appointments': [
          pulled(AppointmentDto.fromDomain(appointment()).toJson()..['status'] = 'rescheduled'),
        ],
        'clients': [
          clientJson(),
          clientJson(id: 'c2')..remove('name'),
        ],
      })).skipped;

      expect(await clients.find('c1'), isNotNull);
      expect(await clients.find('c2'), isNull);
      expect(await AppointmentsRepositoryImpl(db).find('a1'), isNull);
      expect(skipped.map((row) => (row.table, row.id)), [
        ('clients', 'c2'),
        ('appointments', 'a1'),
      ]);
      expect(skipped.last.error, isA<UnknownEnumValueException>());
    });

    test('skips every row of a table this build does not know', () async {
      final skipped = (await sync.applyPulled({
        'client_links': [
          {'id': 'l1'},
        ],
        'clients': [clientJson()],
      })).skipped;

      expect(await clients.find('c1'), isNotNull);
      expect(skipped.single.id, 'l1');
      expect(
        skipped.single.error,
        isA<SyncRowSkippedException>().having((e) => e.reason, 'reason', SyncRowSkip.unknownTable),
      );
    });

    test('skips the children of a skipped parent instead of failing the pull', () async {
      final newerType = pulled(
        ServiceTypeDto.fromDomain(serviceType(id: 's2')).toJson()..['template_key'] = 'heat_pump',
      );
      final skipped = (await sync.applyPulled({
        'service_types': [newerType],
        'clients': [clientJson()],
        'equipment': [pulled(EquipmentDto.fromDomain(equipment(serviceTypeId: 's2')).toJson())],
        'visits': [pulled(VisitDto.fromDomain(visit()).toJson())],
        'visit_items': [pulled(VisitItemDto.fromDomain(visitItem()).toJson())],
      })).skipped;

      expect(await clients.find('c1'), isNotNull);
      expect(await VisitsRepositoryImpl(db).find('v1'), isNotNull);
      expect(await EquipmentRepositoryImpl(db).find('e1'), isNull);
      expect(await db.select(db.visitItems).get(), isEmpty);
      expect(
        skipped.map((row) => (row.table, row.id)),
        unorderedEquals([('service_types', 's2'), ('equipment', 'e1'), ('visit_items', 'i1')]),
      );
    });

    test(
      'an orphaned update leaves the local row as it was, inside a caller transaction',
      () async {
        await clients.upsert(client());
        await ServiceTypesRepositoryImpl(db).upsert(serviceType());
        await EquipmentRepositoryImpl(db).upsert(equipment());
        final moved = pulled(
          EquipmentDto.fromDomain(equipment(serviceTypeId: 's2')).toJson(),
          updatedAt: '2026-09-29T10:00:00Z',
        );

        final skipped = (await db.transaction(
          () => sync.applyPulled({
            'equipment': [moved],
            'clients': [clientJson(name: 'Jan Nowak', at: '2026-09-29T10:00:00Z')],
          }),
        )).skipped;

        expect((await EquipmentRepositoryImpl(db).find('e1'))?.serviceTypeId, 's1');
        expect((await clients.find('c1'))?.name, 'Jan Nowak');
        expect(
          skipped.single.error,
          isA<SyncRowSkippedException>().having(
            (e) => e.reason,
            'reason',
            SyncRowSkip.missingParent,
          ),
        );
      },
    );

    test('a local constraint skips the row: a default copied here under another id', () async {
      await TradesRepositoryImpl(db).upsert(trade(name: null, template: TradeTemplate.chimney));
      final remote = pulled(
        TradeDto.fromDomain(trade(id: 't2', name: null, template: TradeTemplate.chimney)).toJson(),
      );

      final skipped = (await sync.applyPulled({
        'trades': [remote],
        'clients': [clientJson()],
      })).skipped;

      expect(skipped.single.id, 't2');
      expect(
        skipped.single.error,
        isA<SyncRowSkippedException>().having((e) => e.reason, 'reason', SyncRowSkip.localConflict),
      );
      expect(await clients.find('c1'), isNotNull);
    });

    test('stores the profile by user id under the same rule', () async {
      await sync.applyPulled({
        'profiles': [profileJson()],
      });
      await sync.applyPulled({
        'profiles': [profileJson(updatedAt: '2026-09-27T10:00:00Z')..['business_name'] = 'Stara'],
      });

      final row = await db.select(db.profiles).getSingle();
      expect(row.userId, 'u1');
      expect(row.businessName, 'Kominiarstwo Nowak');
      expect(row.reminderOffsetsDays, [30, 7]);
    });
  });

  group('applyStale', () {
    test("stores the server's version even when it is older: a refused change", () async {
      await clients.upsert(client(name: 'Odrzucona zmiana'));
      await db.delete(db.outbox).go();

      final skipped = (await sync.applyStale({
        'clients': [clientJson(name: 'Wersja serwera', at: '2026-09-27T10:00:00Z')],
      })).skipped;

      expect(skipped, isEmpty);
      expect((await clients.find('c1'))?.name, 'Wersja serwera');
      expect(await db.select(db.outbox).get(), isEmpty);
    });

    test('leaves a row the phone wrote again during the push', () async {
      await clients.upsert(client(name: 'Zmiana w trakcie'));

      await sync.applyStale({
        'clients': [clientJson(name: 'Wersja serwera', at: '2026-09-29T10:00:00Z')],
      });

      expect((await clients.find('c1'))?.name, 'Zmiana w trakcie');
      expect(await db.select(db.outbox).get(), hasLength(1));
    });

    test('skips what it cannot decode, like a pull', () async {
      final skipped = (await sync.applyStale({
        'clients': [clientJson()..remove('created_at')],
      })).skipped;

      expect(skipped.single.id, 'c1');
      expect(await clients.find('c1'), isNull);
    });
  });

  group('wipe', () {
    test(
      "deletes the account's rows, its unsent changes and sync_state; keeps the theme",
      () async {
        await sync.applyPulled({
          'profiles': [profileJson()],
        });
        await TradesRepositoryImpl(db).upsert(trade());
        await ServiceTypesRepositoryImpl(db).upsert(serviceType());
        await clients.upsert(client());
        await EquipmentRepositoryImpl(db).upsert(equipment());
        await AppointmentsRepositoryImpl(db).upsert(appointment());
        await VisitsRepositoryImpl(db).upsert(visit());
        await VisitItemsRepositoryImpl(db).upsert(visitItem());
        await RemindersRepositoryImpl(db).upsert(reminder());
        await DevicesRepositoryImpl(db).upsert(device());
        final syncState = SyncStateRepositoryImpl(db);
        await syncState.write(SyncStateKey.userId, 'u1');
        await syncState.write(SyncStateKey.deviceId, 'd1');
        final settings = AppSettingsRepositoryImpl(db);
        for (final key in AppSettingKey.values) {
          await settings.write(key, 'x');
        }
        final lastId = (await sync.watchOutbox().first).lastId!;
        Future<int> count(String table) async =>
            (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle()).read<int>('n');
        final tables = [...SyncRepository.tables, 'outbox', 'sync_state'];
        for (final table in tables) {
          expect(await count(table), greaterThan(0), reason: '$table seeded');
        }

        await sync.wipe();

        for (final table in tables) {
          expect(await count(table), 0, reason: table);
        }
        expect(await settings.read(AppSettingKey.themeMode), 'x');
        expect(await settings.read(AppSettingKey.onboardingDone), isNull);
        expect(await settings.read(AppSettingKey.contactsImportDone), isNull);

        // A write after the wipe gets a newer outbox id, so it still starts a run.
        await clients.upsert(client(id: 'c2'));
        expect((await sync.watchOutbox().first).lastId, greaterThan(lastId));
      },
    );
  });

  test('the drift table names are the wire table names', () {
    expect(
      db.allTables.map((table) => table.actualTableName),
      containsAll(SyncRepository.tables),
    );
  });
}
