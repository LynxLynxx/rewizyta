import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockContactsService() extends Mock implements ContactsService;

class MockClientsService() extends Mock implements ClientsService;

void main() {
  // Made-up numbers that are no Polish mobile, besides the fixture.
  const jan = PickedContact(name: 'Jan Kowalski', phone: '601 234 567', town: 'Nysa');
  const lukasz = PickedContact(name: 'Łukasz', phone: '100 000 001');
  const zofia = PickedContact(name: 'Zofia', phone: '0048 100 000 002');

  const janRow = ContactsImportRowViewModel(
    phone: '+48601234567',
    name: 'Jan Kowalski',
    isInBook: false,
  );
  const lukaszRow = ContactsImportRowViewModel(
    phone: '+48100000001',
    name: 'Łukasz',
    isInBook: false,
  );
  const zofiaRow = ContactsImportRowViewModel(phone: '+48100000002', name: 'Zofia', isInBook: true);
  const loaded = ContactsImportState(
    status: ContactsImportStatus.ready,
    rows: [janRow, lukaszRow, zofiaRow],
  );

  late MockContactsService contacts;
  late MockClientsService clients;

  setUpAll(() => registerFallbackValue(<PickedContact>[]));

  setUp(() {
    contacts = MockContactsService();
    clients = MockClientsService();
    when(contacts.listContacts).thenAnswer((_) async => [zofia, lukasz, jan]);
    when(clients.watchClients).thenAnswer(
      (_) => Stream.value([
        Client(
          id: 'c1',
          name: 'Zofia Testowa',
          phone: '100 000 002',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ]),
    );
    when(() => clients.importContacts(any())).thenAnswer((_) async => 2);
    when(clients.locateClients).thenAnswer((_) async {});
  });

  ContactsImportCubit build() => ContactsImportCubit(contacts, clients);

  test('is loading until the contacts are read', () async {
    final cubit = build();

    expect(cubit.state.status, ContactsImportStatus.loading);
    await cubit.close();
  });

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() emits the rows for the contacts and the clients',
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [loaded],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() with the permission refused',
    setUp: () => when(contacts.listContacts).thenAnswer((_) async => null),
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [const ContactsImportState(status: ContactsImportStatus.denied)],
    verify: (_) => verifyNever(clients.watchClients),
  );

  for (final (source, fail) in <(String, void Function())>[
    ('contacts', () => when(contacts.listContacts).thenThrow(Exception('boom'))),
    (
      'clients',
      () => when(clients.watchClients).thenAnswer((_) => Stream.error(Exception('boom'))),
    ),
  ]) {
    test('init() marks the read failed and reports it when the $source cannot be read', () async {
      fail();
      final cubit = build();
      final error = cubit.errorStream.first;

      await cubit.init();

      expect(cubit.state, const ContactsImportState(status: ContactsImportStatus.failed));
      expect(await error, isNotNull);
      await cubit.close();
    });
  }

  blocTest<ContactsImportCubit, ContactsImportState>(
    'toggle() does nothing while saving',
    build: build,
    seed: () => loaded.copyWith(saving: ContactsImportSaving.saving),
    act: (cubit) => cubit.toggle(janRow.phone),
    expect: () => <ContactsImportState>[],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'toggle() ticks and unticks, and ignores a row in the book',
    build: build,
    seed: () => loaded,
    // Keeping the list spares the list widget a row-by-row comparison on each tick.
    verify: (cubit) => expect(cubit.state.rows, same(loaded.rows)),
    act: (cubit) => cubit
      ..toggle(janRow.phone)
      ..toggle(zofiaRow.phone)
      ..toggle(janRow.phone),
    expect: () => [
      loaded.copyWith(selected: {janRow.phone}),
      loaded,
    ],
  );

  test('submit() imports the ticked contacts, locates them and signals the count', () async {
    final cubit = build();
    await cubit.init();
    cubit
      ..toggle(lukaszRow.phone)
      ..toggle(janRow.phone);
    final signal = cubit.signalStream.first;

    await cubit.submit();

    // With the address, for locateClients.
    verify(() => clients.importContacts([jan, lukasz])).called(1);
    verify(clients.locateClients).called(1);
    expect(await signal, const ContactsImported(count: 2));
    await cubit.close();
  });

  test('submit() imports the contact the row shows, of two with one number', () async {
    const first = PickedContact(name: 'Anna', phone: '+48 601-234-567', town: 'Nysa');
    when(contacts.listContacts).thenAnswer((_) async => [jan, first]);
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);

    await cubit.submit();

    verify(() => clients.importContacts([first])).called(1);
    await cubit.close();
  });

  test('a second submit() while saving does nothing', () async {
    final saving = Completer<int>();
    when(() => clients.importContacts(any())).thenAnswer((_) => saving.future);
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);

    final first = cubit.submit();
    expect(cubit.state.saving, ContactsImportSaving.saving);
    await cubit.submit();
    saving.complete(1);
    await first;

    verify(() => clients.importContacts(any())).called(1);
    await cubit.close();
  });

  blocTest<ContactsImportCubit, ContactsImportState>(
    'a tick after a failed import clears it, a row in the book does not',
    build: build,
    seed: () => loaded.copyWith(selected: {janRow.phone}, saving: ContactsImportSaving.failed),
    act: (cubit) => cubit
      ..toggle(zofiaRow.phone)
      ..toggle(lukaszRow.phone),
    expect: () => [
      loaded.copyWith(selected: {janRow.phone, lukaszRow.phone}),
    ],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'submit() with nothing ticked does nothing',
    build: build,
    seed: () => loaded,
    act: (cubit) => cubit.submit(),
    expect: () => <ContactsImportState>[],
    verify: (_) => verifyNever(() => clients.importContacts(any())),
  );

  test('a failed import keeps the ticks, marks it failed and reports the error', () async {
    when(() => clients.importContacts(any())).thenThrow(Exception('boom'));
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);
    final error = cubit.errorStream.first;

    await cubit.submit();

    expect(
      cubit.state,
      loaded.copyWith(selected: {janRow.phone}, saving: ContactsImportSaving.failed),
    );
    expect(await error, isNotNull);
    verifyNever(clients.locateClients);
    await cubit.close();
  });

  test('a second try after a failed import signals the count and stays saving', () async {
    when(() => clients.importContacts(any())).thenThrow(Exception('boom'));
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);
    await cubit.submit();
    when(() => clients.importContacts(any())).thenAnswer((_) async => 1);
    final signal = cubit.signalStream.first;

    await cubit.submit();

    expect(await signal, const ContactsImported(count: 1));
    expect(cubit.state.saving, ContactsImportSaving.saving);
    // The sheet is closing: a tap on the way out must not import again.
    await cubit.submit();
    verify(() => clients.importContacts(any())).called(2);
    await cubit.close();
  });
}
