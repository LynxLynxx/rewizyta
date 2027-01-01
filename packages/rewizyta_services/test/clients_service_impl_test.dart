import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

import 'helpers/mocks.dart';

class MockClientsRepository() extends Mock implements ClientsRepository;

class MockEquipmentService() extends Mock implements EquipmentService;

class MockVisitsService() extends Mock implements VisitsService;

class MockRemindersService() extends Mock implements RemindersService;

/// Rows in memory; [watchAll] shows what [upsert] left, as the database does.
final class FakeClientsRepository() implements ClientsRepository {
  final rows = <String, Client>{};

  @override
  Stream<List<Client>> watchAll() => Stream.value([
    for (final client in rows.values)
      if (!client.isDeleted) client,
  ]);

  @override
  Stream<Client?> watch(String id) => Stream.value(rows[id]);

  @override
  Future<Client?> find(String id) async => rows[id];

  @override
  Future<List<Client>> findByPhone(String phone) async => [
    for (final client in rows.values)
      if (!client.isDeleted && client.phone == phone) client,
  ];

  @override
  Future<void> upsert(Client client) async => rows[client.id] = client;
}

void main() {
  final now = DateTime.utc(2026, 9, 28, 12);
  late MockClientsRepository repository;
  late MockEquipmentService equipment;
  late MockVisitsService visits;
  late FakeTransactionRunner transaction;
  late MockGeocodingService geocoding;
  late MockRemindersService reminders;
  late FakeAnalyticsService analytics;
  late ClientsServiceImpl service;

  setUpAll(() => registerFallbackValue(Client(id: '', name: '', createdAt: now, updatedAt: now)));

  setUp(() {
    repository = MockClientsRepository();
    equipment = MockEquipmentService();
    visits = MockVisitsService();
    transaction = FakeTransactionRunner();
    geocoding = MockGeocodingService();
    reminders = MockRemindersService();
    analytics = FakeAnalyticsService()
      ..grant()
      ..isInTransaction = () => transaction.isRunning;
    when(() => reminders.cancelPending(any())).thenAnswer((_) async {});
    when(() => repository.upsert(any())).thenAnswer((_) async {});
    service = ClientsServiceImpl(
      repository,
      equipment,
      visits,
      transaction,
      geocoding,
      reminders,
      analytics,
      now: () => now,
    );
  });

  group('findByPhone', () {
    Client withPhone(String name) =>
        Client(id: name, name: name, phone: '+48601234567', createdAt: now, updatedAt: now);

    test('S119: every way of typing the number finds the same client', () async {
      when(
        () => repository.findByPhone('+48601234567'),
      ).thenAnswer((_) async => [withPhone('Jan Kowalski')]);

      for (final typed in ['601234567', '+48 601 234 567', '0048601234567']) {
        expect(await service.findByPhone(typed), [withPhone('Jan Kowalski')], reason: typed);
      }
    });

    test('S119: blank or invalid text finds nobody and asks nothing', () async {
      for (final typed in ['', '  ', 'abc', '123', '+0123456789']) {
        expect(await service.findByPhone(typed), isEmpty, reason: typed);
      }
      verifyNever(() => repository.findByPhone(any()));
    });

    test('S119: the names are in Polish order', () async {
      when(
        () => repository.findByPhone(any()),
      ).thenAnswer((_) async => [withPhone('Zofia'), withPhone('Łukasz'), withPhone('Marek')]);

      final found = await service.findByPhone('601234567');

      expect([for (final client in found) client.name], ['Łukasz', 'Marek', 'Zofia']);
    });
  });

  group('saveClient', () {
    test('creates a client with a phone-generated id and timestamps', () async {
      final client = await service.saveClient(name: ' Jan Kowalski ', phone: '+48601234567');

      expect(client.id, isNotEmpty);
      expect(client.name, 'Jan Kowalski');
      expect(client.phone, '+48601234567');
      expect(client.createdAt, now);
      expect(client.updatedAt, now);
      verify(() => repository.upsert(client)).called(1);
    });

    test('stores blank optional fields as null', () async {
      final client = await service.saveClient(
        name: 'Jan',
        phone: ' ',
        addressLine: '',
        town: '  ',
        postalCode: '',
        note: ' ',
      );

      expect(
        [client.phone, client.addressLine, client.town, client.postalCode, client.note],
        everyElement(isNull),
      );
    });

    test('rejects an empty name', () {
      expect(
        () => service.saveClient(name: '   '),
        throwsA(
          isA<ClientValidationException>().having(
            (e) => e.error,
            'error',
            ClientValidationError.nameEmpty,
          ),
        ),
      );
    });

    test('stores a phone typed the Polish way as E.164', () async {
      for (final typed in [
        '601 234 567',
        '601-234-567',
        '+48 601 234 567',
        '0048601234567',
        // Copied from a messenger, between invisible direction marks.
        '\u202A+48 601 234 567\u202C',
        '\u200E601 234 567',
      ]) {
        final client = await service.saveClient(name: 'Jan', phone: typed);
        expect(client.phone, '+48601234567', reason: typed);
      }
      final foreign = await service.saveClient(name: 'Hans', phone: '+49 151 1234 5678');
      expect(foreign.phone, '+4915112345678');
    });

    test('rejects a phone that is not a number', () {
      for (final typed in ['601 234', '601 234 5678', 'abc', '+0601234567']) {
        expect(
          () => service.saveClient(name: 'Jan', phone: typed),
          throwsA(
            isA<ClientValidationException>().having(
              (e) => e.error,
              'error',
              ClientValidationError.phoneInvalid,
            ),
          ),
          reason: typed,
        );
      }
    });

    group('updating', () {
      final created = DateTime.utc(2025);

      setUp(() {
        when(() => repository.find('c1')).thenAnswer(
          (_) async => Client(
            id: 'c1',
            name: 'Old',
            addressLine: 'ul. Leśna 12',
            town: 'Nowy Targ',
            postalCode: '34-400',
            lat: 49.48,
            lng: 20.03,
            contactId: 'contact-1',
            createdAt: created,
            updatedAt: created,
          ),
        );
      });

      test('keeps createdAt, the contact link and the coordinates of the same address', () async {
        final client = await service.saveClient(
          id: 'c1',
          name: 'New',
          addressLine: ' ul. Leśna 12 ',
          town: 'Nowy Targ',
          postalCode: '34-400',
        );

        expect(client.id, 'c1');
        expect(client.name, 'New');
        expect(client.addressLine, 'ul. Leśna 12');
        expect(client.lat, 49.48);
        expect(client.lng, 20.03);
        expect(client.contactId, 'contact-1');
        expect(client.createdAt, created);
        expect(client.updatedAt, now);
      });

      test('keeps the coordinates when the form sends blanks for missing fields', () async {
        when(() => repository.find('c2')).thenAnswer(
          (_) async => Client(
            id: 'c2',
            name: 'Anna',
            town: 'Nowy Targ',
            lat: 49.48,
            lng: 20.03,
            createdAt: created,
            updatedAt: created,
          ),
        );

        final client = await service.saveClient(
          id: 'c2',
          name: 'Anna',
          addressLine: '',
          town: 'Nowy Targ',
          postalCode: ' ',
        );

        expect(client.addressLine, isNull);
        expect(client.lat, 49.48);
        expect(client.lng, 20.03);
      });

      test('keeps the coordinates when a stored address only loses its whitespace', () async {
        when(() => repository.find('c3')).thenAnswer(
          (_) async => Client(
            id: 'c3',
            name: 'Jan',
            addressLine: ' ul. Leśna 12 ',
            town: 'Nowy Targ ',
            lat: 49.48,
            lng: 20.03,
            createdAt: created,
            updatedAt: created,
          ),
        );

        final client = await service.saveClient(
          id: 'c3',
          name: 'Jan',
          addressLine: 'ul. Leśna 12',
          town: 'Nowy Targ',
        );

        expect(client.lat, 49.48);
        expect(client.lng, 20.03);
      });

      test('stamps an edit past a row that is ahead of the clock', () async {
        final ahead = now.add(const Duration(hours: 1));
        when(() => repository.find('c4')).thenAnswer(
          (_) async => Client(id: 'c4', name: 'Jan', createdAt: created, updatedAt: ahead),
        );

        final client = await service.saveClient(id: 'c4', name: 'Anna');

        expect(client.updatedAt, ahead.add(const Duration(milliseconds: 1)));
      });

      test('drops the coordinates when the address changes', () async {
        final client = await service.saveClient(
          id: 'c1',
          name: 'Old',
          addressLine: 'ul. Leśna 14',
          town: 'Nowy Targ',
          postalCode: '34-400',
        );

        expect(client.lat, isNull);
        expect(client.lng, isNull);
        expect(client.contactId, 'contact-1');
      });
    });
  });

  group("the client's reminders switch", () {
    Client stored({required bool enabled}) {
      final client = Client(
        id: 'c1',
        name: 'Jan',
        remindersEnabled: enabled,
        createdAt: now,
        updatedAt: now,
      );
      when(() => repository.find('c1')).thenAnswer((_) async => client);
      return client;
    }

    test('S464: a new client has reminders on and cancels nothing', () async {
      final client = await service.saveClient(name: 'Jan');

      expect(client.remindersEnabled, isTrue);
      verifyNever(() => reminders.cancelPending(any()));
    });

    test('S464: saving it off cancels the pending reminders in the same transaction', () async {
      stored(enabled: true);
      when(() => repository.upsert(any())).thenAnswer((_) async {
        expect(transaction.isRunning, isTrue);
      });
      when(() => reminders.cancelPending('c1')).thenAnswer((_) async {
        expect(transaction.isRunning, isTrue);
      });

      final client = await service.saveClient(id: 'c1', name: 'Jan', remindersEnabled: false);

      expect(client.remindersEnabled, isFalse);
      verifyInOrder([
        () => repository.upsert(client),
        () => reminders.cancelPending('c1'),
      ]);
      expect(transaction.runs, 1);
    });

    test('an edit that leaves it out keeps it off', () async {
      stored(enabled: false);

      final client = await service.saveClient(id: 'c1', name: 'Jan');

      expect(client.remindersEnabled, isFalse);
    });

    test('S464: saving it on again cancels and creates nothing', () async {
      stored(enabled: false);

      final client = await service.saveClient(id: 'c1', name: 'Jan', remindersEnabled: true);

      expect(client.remindersEnabled, isTrue);
      verifyZeroInteractions(reminders);
    });

    test('S464: saveClientWithEquipment passes it on', () async {
      stored(enabled: true);
      when(() => equipment.findByClient('c1')).thenAnswer((_) async => []);

      final client = await service.saveClientWithEquipment(
        id: 'c1',
        name: 'Jan',
        remindersEnabled: false,
        equipment: const [],
      );

      expect(client.remindersEnabled, isFalse);
      verify(() => reminders.cancelPending('c1')).called(1);
    });
  });

  test('watchClients sorts the repository stream in Polish order', () async {
    Client named(String name) => Client(id: name, name: name, createdAt: now, updatedAt: now);
    when(() => repository.watchAll()).thenAnswer(
      (_) => Stream.value([named('Żak'), named('Łoś'), named('Zych')]),
    );

    final clients = await service.watchClients().first;

    expect(clients.map((c) => c.name), ['Łoś', 'Zych', 'Żak']);
  });

  test('watchClient emits the client and an error while it is unknown', () async {
    final jan = Client(id: 'c1', name: 'Jan', createdAt: now, updatedAt: now);
    when(() => repository.watch('c1')).thenAnswer((_) => Stream.fromIterable([null, jan]));

    await expectLater(
      service.watchClient('c1'),
      emitsInOrder([emitsError(isA<ClientNotFoundException>()), jan]),
    );
  });

  group('delete and restore', () {
    final earlier = now.subtract(const Duration(days: 1));
    final ahead = now.add(const Duration(minutes: 5));
    final justAfterAhead = ahead.add(const Duration(milliseconds: 1));

    void stub({required DateTime updatedAt, DateTime? deletedAt}) =>
        when(() => repository.find('c1')).thenAnswer(
          (_) async => Client(
            id: 'c1',
            name: 'Jan',
            createdAt: earlier,
            updatedAt: updatedAt,
            deletedAt: deletedAt,
          ),
        );

    Client saved() => verify(() => repository.upsert(captureAny())).captured.single as Client;

    test('deleteClient soft-deletes, then cancels the reminders, in one transaction', () async {
      when(() => repository.find('c1')).thenAnswer((_) async {
        expect(transaction.isRunning, isTrue);
        return Client(id: 'c1', name: 'Jan', createdAt: earlier, updatedAt: earlier);
      });
      when(() => reminders.cancelPending('c1')).thenAnswer((_) async {
        expect(transaction.isRunning, isTrue);
      });

      await service.deleteClient('c1');

      final client =
          verifyInOrder([
                () => repository.upsert(captureAny()),
                () => reminders.cancelPending('c1'),
              ]).first.captured.single
              as Client;
      expect(client.deletedAt, now);
      expect(client.updatedAt, now);
      expect(transaction.runs, 1);
    });

    test('deleteClient stamps past a row that is ahead of the clock', () async {
      stub(updatedAt: ahead);

      await service.deleteClient('c1');

      final client = saved();
      expect(client.updatedAt, justAfterAhead);
      expect(client.deletedAt, justAfterAhead);
    });

    test('restoreClient clears deletedAt and leaves the reminders alone', () async {
      stub(updatedAt: earlier, deletedAt: earlier);

      await service.restoreClient('c1');

      final client = saved();
      expect(client.deletedAt, isNull);
      expect(client.updatedAt, now);
      verifyZeroInteractions(reminders);
    });

    test('restoreClient stamps past a row that is ahead of the clock', () async {
      stub(updatedAt: ahead, deletedAt: earlier);

      await service.restoreClient('c1');

      expect(saved().updatedAt, justAfterAhead);
    });
  });

  test('getClient throws when the id is unknown', () {
    when(() => repository.find('missing')).thenAnswer((_) async => null);

    expect(() => service.getClient('missing'), throwsA(isA<ClientNotFoundException>()));
  });

  group('saveClientWithEquipment', () {
    Equipment row(String id, {String? label, int count = 1, String? note}) => Equipment(
      id: id,
      clientId: 'c',
      serviceTypeId: 'yearly',
      label: label,
      count: count,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    final stored = Client(id: 'c', name: 'Jan', createdAt: now, updatedAt: now);

    setUp(() {
      when(() => repository.find('c')).thenAnswer((_) async => stored);
      when(() => equipment.findByClient(any())).thenAnswer((_) async => const []);
      when(() => equipment.deleteEquipment(any())).thenAnswer((_) async {});
      var nextId = 0;
      when(
        () => equipment.saveEquipment(
          id: any(named: 'id'),
          clientId: any(named: 'clientId'),
          serviceTypeId: any(named: 'serviceTypeId'),
          label: any(named: 'label'),
          count: any(named: 'count'),
          note: any(named: 'note'),
        ),
      ).thenAnswer((_) async => row('new${nextId++}'));
      when(
        () => visits.saveVisit(
          clientId: any(named: 'clientId'),
          doneAt: any(named: 'doneAt'),
          equipmentIds: any(named: 'equipmentIds'),
          isHistory: true,
        ),
      ).thenAnswer(
        (_) async => Visit(id: 'v', clientId: 'c', doneAt: now, createdAt: now, updatedAt: now),
      );
    });

    Future<Client> save(List<EquipmentDraft> drafts) =>
        service.saveClientWithEquipment(id: 'c', name: 'Jan', equipment: drafts);

    test('runs in one transaction', () async {
      await save(const []);

      expect(transaction.runs, 1);
    });

    test('adds a new row and records no visit without a date', () async {
      await save(const [EquipmentDraft(serviceTypeId: 'yearly', label: ' Kuchnia ')]);

      verify(
        () => equipment.saveEquipment(clientId: 'c', serviceTypeId: 'yearly', label: 'Kuchnia'),
      ).called(1);
      verifyNever(
        () => visits.saveVisit(
          clientId: any(named: 'clientId'),
          doneAt: any(named: 'doneAt'),
          equipmentIds: any(named: 'equipmentIds'),
          isHistory: any(named: 'isHistory'),
        ),
      );
    });

    test('rows of the same day share one visit, another day gets its own', () async {
      final day = DateTime.utc(2025, 10, 14);
      final otherDay = DateTime.utc(2025, 3);

      await save([
        EquipmentDraft(serviceTypeId: 'yearly', lastVisitAt: day),
        EquipmentDraft(serviceTypeId: 'yearly', lastVisitAt: day),
        EquipmentDraft(serviceTypeId: 'yearly', lastVisitAt: otherDay),
      ]);

      verify(
        () => visits.saveVisit(
          clientId: 'c',
          doneAt: day,
          equipmentIds: {'new0', 'new1'},
          isHistory: true,
        ),
      ).called(1);
      verify(
        () => visits.saveVisit(
          clientId: 'c',
          doneAt: otherDay,
          equipmentIds: {'new2'},
          isHistory: true,
        ),
      ).called(1);
    });

    test('S353: a new client with a last visit gives client_added and marks it history', () async {
      final day = DateTime.utc(2025, 10, 14);
      when(() => equipment.findByClient(any())).thenAnswer((_) async => []);

      await service.saveClientWithEquipment(
        name: 'Jan',
        equipment: [EquipmentDraft(serviceTypeId: 'yearly', lastVisitAt: day)],
      );

      verify(
        () => visits.saveVisit(
          clientId: any(named: 'clientId'),
          doneAt: day,
          equipmentIds: {'new0'},
          isHistory: true,
        ),
      ).called(1);
      expect(analytics.names, ['client_added']);
    });

    test('soft-deletes live equipment missing from the drafts', () async {
      when(() => equipment.findByClient('c')).thenAnswer((_) async => [row('kept'), row('gone')]);

      await save(const [EquipmentDraft(id: 'kept', serviceTypeId: 'yearly')]);

      verify(() => equipment.deleteEquipment('gone')).called(1);
      verifyNever(() => equipment.deleteEquipment('kept'));
    });

    test('does not write a row the form left as it was', () async {
      when(() => equipment.findByClient('c')).thenAnswer((_) async => [row('e', label: 'Kuchnia')]);

      await save(const [EquipmentDraft(id: 'e', serviceTypeId: 'yearly', label: 'Kuchnia')]);

      verifyNever(
        () => equipment.saveEquipment(
          id: any(named: 'id'),
          clientId: any(named: 'clientId'),
          serviceTypeId: any(named: 'serviceTypeId'),
          label: any(named: 'label'),
          count: any(named: 'count'),
          note: any(named: 'note'),
        ),
      );
    });

    test('an edited row keeps the count and note the form does not show', () async {
      when(() => equipment.findByClient('c'))
          .thenAnswer((_) async => [row('e', count: 3, note: 'N')]);

      await save(const [EquipmentDraft(id: 'e', serviceTypeId: 'quarterly')]);

      verify(
        () => equipment.saveEquipment(
          id: 'e',
          clientId: 'c',
          serviceTypeId: 'quarterly',
          count: 3,
          note: 'N',
        ),
      ).called(1);
    });
  });
  group('importContacts', () {
    late FakeClientsRepository rows;
    late ClientsServiceImpl importing;

    setUp(() {
      rows = FakeClientsRepository();
      importing = ClientsServiceImpl(
        rows,
        equipment,
        visits,
        transaction,
        geocoding,
        reminders,
        analytics,
        now: () => now,
      );
    });

    void store({DateTime? deletedAt}) => rows.rows['c1'] = Client(
      id: 'c1',
      name: 'Jan',
      phone: '+48601234567',
      createdAt: now,
      updatedAt: now,
      deletedAt: deletedAt,
    );

    test('adds the contacts in one transaction, addresses kept', () async {
      final added = await importing.importContacts(const [
        PickedContact(
          name: ' Anna Testowa ',
          phone: '601 234 567',
          addressLine: 'ul. Polna 3',
          postalCode: '37-100',
          town: 'Łańcut',
        ),
        PickedContact(name: 'Bez Numeru'),
      ]);

      expect(added, 2);
      expect(transaction.runs, 1);
      final anna = rows.rows.values.firstWhere((c) => c.name == 'Anna Testowa');
      expect(
        [anna.phone, anna.addressLine, anna.postalCode, anna.town],
        ['+48601234567', 'ul. Polna 3', '37-100', 'Łańcut'],
      );
      expect(rows.rows, hasLength(2));
    });

    test('S464: an imported client has reminders on', () async {
      await importing.importContacts(const [PickedContact(name: 'Jan')]);

      expect(rows.rows.values.single.remindersEnabled, isTrue);
    });

    test('S452: cuts a contact to the limits', () async {
      await importing.importContacts([
        PickedContact(name: 'n' * 250, addressLine: 'a' * 350, town: 't' * 250),
      ]);

      final client = rows.rows.values.single;
      expect(client.name, 'n' * TextLimits.name);
      expect(client.addressLine, 'a' * TextLimits.address);
      expect(client.town, 't' * TextLimits.name);
    });

    test('skips a number already in the book in another spelling', () async {
      store();

      final added = await importing.importContacts(const [
        PickedContact(name: 'Janek', phone: '601 234 567'),
      ]);

      expect(added, 0);
      expect(rows.rows.keys, ['c1']);
    });

    test('adds a number repeated in the list once', () async {
      final added = await importing.importContacts(const [
        PickedContact(name: 'Jan', phone: '601 234 567'),
        PickedContact(name: 'Jan praca', phone: '+48 601-234-567'),
      ]);

      expect(added, 1);
      expect(rows.rows.values.single.name, 'Jan');
    });

    test("adds a deleted client's number again", () async {
      store(deletedAt: now);

      final added = await importing.importContacts(const [
        PickedContact(name: 'Jan', phone: '601 234 567'),
      ]);

      expect(added, 1);
      expect(rows.rows, hasLength(2));
    });

    test('throws on an invalid phone', () async {
      await expectLater(
        importing.importContacts(const [PickedContact(name: 'Jan', phone: '601 234')]),
        throwsA(
          isA<ClientValidationException>().having(
            (e) => e.error,
            'error',
            ClientValidationError.phoneInvalid,
          ),
        ),
      );
      expect(rows.rows, isEmpty);
    });
  });

  group('locateClients', () {
    final created = DateTime.utc(2026);
    const polna = 'ul. Polna 3, 37-100 Łańcut';
    const inPoland = (lat: 50.07, lng: 22.24);
    late FakeClientsRepository rows;
    late ClientsServiceImpl locating;

    Client client(
      String id, {
      String? addressLine = 'ul. Polna 3',
      String? postalCode = '37-100',
      String? town = 'Łańcut',
      double? lat,
      double? lng,
      DateTime? deletedAt,
    }) => Client(
      id: id,
      name: 'Klient $id',
      phone: '+48601234567',
      note: 'Pies na podwórku',
      addressLine: addressLine,
      postalCode: postalCode,
      town: town,
      lat: lat,
      lng: lng,
      createdAt: created,
      updatedAt: created,
      deletedAt: deletedAt,
    );

    void store(Client client) => rows.rows[client.id] = client;

    setUp(() {
      rows = FakeClientsRepository();
      locating = ClientsServiceImpl(
        rows,
        equipment,
        visits,
        transaction,
        geocoding,
        reminders,
        analytics,
        now: () => now,
      );
      when(() => geocoding.locate(any())).thenAnswer((_) async => inPoland);
    });

    test('saves the coordinates, looked up by the address alone', () async {
      store(client('c1'));

      await locating.locateClients();

      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1'], client('c1', lat: 50.07, lng: 22.24).copyWith(updatedAt: now));
      // The re-read and the write, not the lookup.
      expect(transaction.runs, 1);
    });

    test('stamps the coordinates past a row that is ahead of the clock', () async {
      final ahead = now.add(const Duration(hours: 1));
      store(client('c1').copyWith(updatedAt: ahead));

      await locating.locateClients();

      expect(rows.rows['c1']!.updatedAt, ahead.add(const Duration(milliseconds: 1)));
    });

    test('leaves out the empty address parts', () async {
      store(client('c1', addressLine: 'Wola Mała 12', postalCode: null));
      store(client('c2', addressLine: null, postalCode: ' '));
      store(client('c3', addressLine: null, town: null));

      await locating.locateClients();

      verify(() => geocoding.locate('Wola Mała 12, Łańcut')).called(1);
      verify(() => geocoding.locate('Łańcut')).called(1);
      verify(() => geocoding.locate('37-100')).called(1);
    });

    test('skips located, address-less and deleted clients', () async {
      store(client('located', lat: 50, lng: 22));
      store(client('nowhere', addressLine: null, postalCode: null, town: null));
      store(client('deleted', deletedAt: created));

      await locating.locateClients();

      verifyNever(() => geocoding.locate(any()));
      expect(rows.rows['nowhere']!.lat, isNull);
      expect(rows.rows['deleted']!.lat, isNull);
    });

    test('an address found nowhere is not asked again until it changes', () async {
      when(() => geocoding.locate(any())).thenAnswer((_) async => null);
      store(client('c1'));

      await locating.locateClients();
      await locating.locateClients();

      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1']!.lat, isNull);

      store(client('c1', addressLine: 'ul. Polna 5'));
      await locating.locateClients();

      verify(() => geocoding.locate('ul. Polna 5, 37-100 Łańcut')).called(1);
    });

    test('a match outside Poland counts as not found', () async {
      when(() => geocoding.locate(any())).thenAnswer((_) async => (lat: 48.0, lng: 10.0));
      store(client('c1'));

      await locating.locateClients();
      await locating.locateClients();

      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1']!.lat, isNull);
    });

    test('an unavailable geocoder skips that client for the run, and the next call tries '
        'it again', () async {
      // iOS reports a plain "no match" this way too, so one bad address must
      // not hold up the clients after it.
      when(() => geocoding.locate(polna)).thenThrow(const GeocoderUnavailableException());
      store(client('c1'));
      store(client('c2', addressLine: 'ul. Leśna 1'));

      await locating.locateClients();

      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1']!.lat, isNull);
      expect(rows.rows['c2']!.lat, 50.07);

      when(() => geocoding.locate(polna)).thenAnswer((_) async => inPoland);
      await locating.locateClients();

      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1']!.lat, 50.07);
    });

    test('an address changed while it was looked up is not written', () async {
      final pending = Completer<LatLng?>();
      when(() => geocoding.locate(polna)).thenAnswer((_) => pending.future);
      when(() => geocoding.locate('ul. Polna 5, 37-100 Łańcut')).thenAnswer((_) async => null);
      store(client('c1'));

      final run = locating.locateClients();
      await Future<void>.delayed(Duration.zero);
      store(client('c1', addressLine: 'ul. Polna 5'));
      pending.complete(inPoland);
      await run;

      expect(rows.rows['c1'], client('c1', addressLine: 'ul. Polna 5'));
    });

    test('a call during a run joins it', () async {
      final pending = Completer<LatLng?>();
      when(() => geocoding.locate(any())).thenAnswer((_) => pending.future);
      store(client('c1'));

      final first = locating.locateClients();
      final second = locating.locateClients();
      pending.complete(inPoland);
      await Future.wait([first, second]);

      expect(second, same(first));
      verify(() => geocoding.locate(polna)).called(1);
      expect(rows.rows['c1']!.lat, 50.07);
    });

    test('a client saved during a run is located by the same run', () async {
      final pending = Completer<LatLng?>();
      when(() => geocoding.locate(polna)).thenAnswer((_) => pending.future);
      store(client('c1'));

      final run = locating.locateClients();
      await Future<void>.delayed(Duration.zero);
      store(client('c2', addressLine: 'ul. Leśna 1'));
      pending.complete(inPoland);
      await run;

      verify(() => geocoding.locate('ul. Leśna 1, 37-100 Łańcut')).called(1);
      expect(rows.rows['c2']!.lat, 50.07);
    });

    test('a database failure ends the run quietly', () async {
      when(() => repository.watchAll())
          .thenAnswer((_) => Stream.error(const ClientNotFoundException('x')));

      await expectLater(service.locateClients(), completes);
      verifyNever(() => geocoding.locate(any()));
    });
  });

  group('client_added', () {
    late FakeClientsRepository rows;
    late ClientsServiceImpl adding;

    setUp(() {
      rows = FakeClientsRepository();
      adding = ClientsServiceImpl(
        rows,
        equipment,
        visits,
        transaction,
        geocoding,
        reminders,
        analytics,
        now: () => now,
      );
      when(() => equipment.findByClient(any())).thenAnswer((_) async => []);
    });

    Future<Client> add({String? id}) =>
        adding.saveClientWithEquipment(id: id, name: 'Jan', equipment: const []);

    Future<int> import() => adding.importContacts(const [
      PickedContact(name: 'Anna', phone: '100 000 001'),
      PickedContact(name: 'Ola', phone: '100 000 002'),
      PickedContact(name: 'Ewa', phone: '100 000 003'),
    ]);

    test('S351: a new client gives one event after the transaction', () async {
      await add();

      expect(analytics.names, ['client_added']);
      expect(analytics.events.single.properties, isEmpty);
      expect(analytics.events.single.inTransaction, isFalse);
    });

    test('S351: an edit and a plain saveClient give none', () async {
      final client = await adding.saveClient(name: 'Jan');
      await add(id: client.id);

      expect(analytics.events, isEmpty);
    });

    test('S351: a save that throws gives none', () async {
      await expectLater(
        adding.saveClientWithEquipment(name: ' ', equipment: const []),
        throwsA(isA<ClientValidationException>()),
      );
      when(() => equipment.findByClient(any())).thenThrow(StateError('database is locked'));
      await expectLater(add(), throwsStateError);

      expect(analytics.events, isEmpty);
    });

    test('S352: an import of three contacts gives one event after the transaction', () async {
      expect(await import(), 3);

      expect(analytics.names, ['client_added']);
      expect(analytics.events.single.properties, isEmpty);
      expect(analytics.events.single.inTransaction, isFalse);
    });

    test('S352: an import where every number is taken gives none', () async {
      await import();
      analytics.events.clear();

      expect(await import(), 0);
      expect(analytics.events, isEmpty);
    });

    test('S352: an import that throws gives none', () async {
      await expectLater(
        adding.importContacts(const [PickedContact(name: 'Anna'), PickedContact(name: '')]),
        throwsA(isA<ClientValidationException>()),
      );

      expect(analytics.events, isEmpty);
    });

    for (final MapEntry(key: how, value: capture) in analyticsFailures.entries) {
      test('S354: a save and an import finish when capture $how', () async {
        analytics.onCapture = capture;

        expect((await add()).name, 'Jan');
        expect(await import(), 3);
      });
    }
  });
}
