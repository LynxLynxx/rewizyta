import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockContactsService() extends Mock implements ContactsService;

class MockClientsService() extends Mock implements ClientsService;

void main() {
  // Made-up numbers that are no Polish mobile, besides the fixture.
  const jan = PickedContact(name: 'Jan Kowalski', phone: '601 234 567', town: 'Nysa');
  const lukasz = PickedContact(name: 'Łukasz', phone: '100 000 001');
  const zofia = PickedContact(name: 'Zofia', phone: '0048 100 000 002');

  const janRow = ContactsImportRow(phone: '+48601234567', name: 'Jan Kowalski', isInBook: false);
  const lukaszRow = ContactsImportRow(phone: '+48100000001', name: 'Łukasz', isInBook: false);
  const zofiaRow = ContactsImportRow(phone: '+48100000002', name: 'Zofia', isInBook: true);
  const loaded = ContactsImportState(isLoading: false, rows: [janRow, lukaszRow, zofiaRow]);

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
          phone: '+48100000002',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
      ]),
    );
    when(() => clients.importContacts(any())).thenAnswer((_) async => 2);
    when(clients.locateClients).thenAnswer((_) async {});
  });

  ContactsImportCubit build() => ContactsImportCubit(contacts, clients);

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() lists named contacts with a valid number in Polish order, marking those in the book',
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [loaded],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() drops a contact without a name or a valid number, and repeats of a number',
    setUp: () => when(contacts.listContacts).thenAnswer(
      (_) async => const [
        PickedContact(name: 'Zenon', phone: '+48 601-234-567'),
        jan,
        PickedContact(name: ' ', phone: '100 000 003'),
        PickedContact(name: 'Bez numeru'),
        PickedContact(name: 'Zły numer', phone: '123'),
      ],
    ),
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [
      const ContactsImportState(isLoading: false, rows: [janRow]),
    ],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() with the permission refused',
    setUp: () => when(contacts.listContacts).thenAnswer((_) async => null),
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [const ContactsImportState(isLoading: false, isDenied: true)],
    verify: (_) => verifyNever(clients.watchClients),
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() marks the read failed when the contacts cannot be read',
    setUp: () => when(contacts.listContacts).thenThrow(Exception('boom')),
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [const ContactsImportState(isLoading: false, isFailed: true)],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'init() marks the read failed when the clients cannot be read',
    setUp: () => when(clients.watchClients).thenAnswer((_) => Stream.error(Exception('boom'))),
    build: build,
    act: (cubit) => cubit.init(),
    expect: () => [const ContactsImportState(isLoading: false, isFailed: true)],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'toggle() does nothing while saving',
    build: build,
    seed: () => loaded.copyWith(isSaving: true),
    act: (cubit) => cubit.toggle(janRow.phone),
    expect: () => <ContactsImportState>[],
  );

  blocTest<ContactsImportCubit, ContactsImportState>(
    'toggle() ticks and unticks, and ignores a row in the book',
    build: build,
    seed: () => loaded,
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

  test('a second submit() while saving does nothing', () async {
    final saving = Completer<int>();
    when(() => clients.importContacts(any())).thenAnswer((_) => saving.future);
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);

    final first = cubit.submit();
    expect(cubit.state.isSaving, isTrue);
    await cubit.submit();
    saving.complete(1);
    await first;

    verify(() => clients.importContacts(any())).called(1);
    await cubit.close();
  });

  blocTest<ContactsImportCubit, ContactsImportState>(
    'submit() with nothing ticked does nothing',
    build: build,
    seed: () => loaded,
    act: (cubit) => cubit.submit(),
    expect: () => <ContactsImportState>[],
    verify: (_) => verifyNever(() => clients.importContacts(any())),
  );

  test('a failed import keeps the ticks, ends saving and reports the error', () async {
    when(() => clients.importContacts(any())).thenThrow(Exception('boom'));
    final cubit = build();
    await cubit.init();
    cubit.toggle(janRow.phone);
    final error = cubit.errorStream.first;

    await cubit.submit();

    expect(cubit.state, loaded.copyWith(selected: {janRow.phone}));
    await error;
    verifyNever(clients.locateClients);
    await cubit.close();
  });
}
