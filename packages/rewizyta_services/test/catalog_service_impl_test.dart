import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:test/test.dart';
import 'package:uuid/uuid.dart';

import 'helpers/mocks.dart';

// Computed outside Dart: uuid5(UUID(userId), template_key).
const userId = 'a3c2f1d4-5b6e-4f70-8a91-b2c3d4e5f607';
const chimneyTradeId = '1afe87e6-4e46-5a12-b420-b576b7d969a8';
const chimneyInspectionId = '5371fcbc-cfea-52b8-be6b-1e5ba933f61c';

void main() {
  final earlier = DateTime.utc(2026, 9, 2);
  final now = DateTime.utc(2026, 10, 6, 12);
  // The `updated_at` of a new default: older than any edit (S101).
  final copiedAt = DateTime.utc(1970);
  late MockTradesRepository trades;
  late MockServiceTypesRepository serviceTypes;
  late MockEquipmentRepository equipment;
  late MockVisitsRepository visits;
  late FakeTransactionRunner transaction;
  late UserSessionObserverImpl session;
  late FakeSyncStateRepository syncState;
  late SyncStatusObserverImpl status;
  late CatalogServiceImpl service;

  List<Trade> upsertedTrades() => verify(() => trades.upsert(captureAny())).captured.cast<Trade>();
  List<ServiceType> upsertedTypes() =>
      verify(() => serviceTypes.upsert(captureAny())).captured.cast<ServiceType>();

  setUpAll(() {
    registerFallbackValue(Trade(id: '', name: '', createdAt: now, updatedAt: now));
    registerFallbackValue(
      ServiceType(id: '', name: '', cycleMonths: 1, createdAt: now, updatedAt: now),
    );
    registerFallbackValue(
      Equipment(id: '', clientId: '', serviceTypeId: '', createdAt: now, updatedAt: now),
    );
    registerFallbackValue(TradeTemplate.chimney);
    registerFallbackValue(ServiceTypeTemplate.chimneyInspection);
  });

  setUp(() {
    trades = MockTradesRepository();
    serviceTypes = MockServiceTypesRepository();
    equipment = MockEquipmentRepository();
    visits = MockVisitsRepository();
    transaction = FakeTransactionRunner();
    session = UserSessionObserverImpl();
    syncState = FakeSyncStateRepository();
    status = SyncStatusObserverImpl();
    when(() => trades.find(any())).thenAnswer((_) async => null);
    when(() => trades.findByTemplate(any())).thenAnswer((_) async => null);
    when(() => serviceTypes.findByTemplate(any())).thenAnswer((_) async => null);
    when(() => trades.upsert(any())).thenAnswer((_) async {});
    when(() => serviceTypes.upsert(any())).thenAnswer((_) async {});
    when(() => equipment.upsert(any())).thenAnswer((_) async {});
    service = CatalogServiceImpl(
      trades,
      serviceTypes,
      equipment,
      visits,
      transaction,
      session,
      syncState,
      status,
      serviceTypeName: (template) => 'Nazwa ${template.name}',
      now: () => now,
    );
  });

  tearDown(() async {
    await session.dispose();
    await status.dispose();
  });

  group('copyDefaults', () {
    test('a signed-in copy gets ids derived from the user id and the template key', () async {
      // Computed outside Dart: uuid5(UUID(user id), template_key).
      session.session = const UserSession(userId: 'a3c2f1d4-5b6e-4f70-8a91-b2c3d4e5f607');
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';

      await service.copyDefaults([TradeTemplate.chimney, TradeTemplate.boiler]);

      final tradeIds = {for (final t in upsertedTrades()) t.template: t.id};
      final typeIds = {for (final t in upsertedTypes()) t.template: t.id};
      expect(tradeIds[TradeTemplate.chimney], '1afe87e6-4e46-5a12-b420-b576b7d969a8');
      expect(tradeIds[TradeTemplate.boiler], '8d6465ce-6e60-5a5e-8cd6-9b6e98e35326');
      expect(
        typeIds[ServiceTypeTemplate.chimneyInspection],
        '5371fcbc-cfea-52b8-be6b-1e5ba933f61c',
      );
      expect(typeIds[ServiceTypeTemplate.boilerService], '55c9cc74-07e3-5d8b-b562-d7d86583503d');
    });

    test(
      'signed in before the first pull has finished, copying refuses and ensuring waits',
      () async {
        // A copy now could add trades the account never picked.
        session.session = const UserSession(userId: 'a3c2f1d4-5b6e-4f70-8a91-b2c3d4e5f607');
        when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const []));

        await expectLater(
          service.copyDefaults(TradeTemplate.values),
          throwsA(isA<CatalogNotSyncedException>()),
        );
        await service.ensureDefaults();

        verifyNever(() => trades.upsert(any()));
        verifyNever(() => serviceTypes.upsert(any()));
      },
    );

    test('without a session the ids are random v4 ones', () async {
      await service.copyDefaults([TradeTemplate.gas]);

      final id = upsertedTrades().single.id;
      expect(id, matches(RegExp('^[0-9a-f]{8}-[0-9a-f]{4}-4')));
      final again = CatalogServiceImpl(
        trades,
        serviceTypes,
        equipment,
        visits,
        transaction,
        session,
        syncState,
        status,
        serviceTypeName: (template) => template.name,
      );
      clearInteractions(trades);
      await again.copyDefaults([TradeTemplate.gas]);
      expect(upsertedTrades().single.id, isNot(id));
    });

    test('copies the picked trades and their service types in one transaction', () async {
      await service.copyDefaults([TradeTemplate.boiler, TradeTemplate.chimney]);

      expect(transaction.runs, 1);
      final copiedTrades = upsertedTrades();
      expect(copiedTrades.map((t) => (t.template, t.name, t.sortOrder)), [
        (TradeTemplate.chimney, null, 0),
        (TradeTemplate.boiler, null, 2),
      ]);
      expect(copiedTrades.map((t) => (t.createdAt, t.updatedAt)), everyElement((now, copiedAt)));

      final chimney = copiedTrades.first;
      final copiedTypes = upsertedTypes();
      expect(copiedTypes.map((s) => s.template), [
        ServiceTypeTemplate.chimneyInspection,
        ServiceTypeTemplate.chimneySweepSolid,
        ServiceTypeTemplate.chimneySweepGas,
        ServiceTypeTemplate.boilerService,
      ]);
      expect(copiedTypes[1].tradeId, chimney.id);
      expect(copiedTypes[1].name, isNull);
      expect(copiedTypes[1].cycleMonths, 3);
      // Unique across the trades, so a picker of all types has a stable order.
      expect(copiedTypes.map((s) => s.sortOrder), [0, 1, 2, 4]);
      expect(copiedTypes.last.tradeId, copiedTrades.last.id);
      expect({...copiedTrades.map((t) => t.id), ...copiedTypes.map((s) => s.id)}, hasLength(6));
    });

    test('new defaults carry an old updatedAt, so an edit made after is later (S101)', () async {
      await service.copyDefaults([TradeTemplate.chimney]);

      final types = upsertedTypes();
      expect(types.map((s) => (s.createdAt, s.updatedAt)), everyElement((now, copiedAt)));
      final copy = types.first;
      expect(copy.updatedAt.isBefore(now), isTrue);

      when(() => serviceTypes.find(copy.id)).thenAnswer((_) async => copy);
      when(() => equipment.findByServiceType(copy.id)).thenAnswer((_) async => []);
      await service.saveServiceType(id: copy.id, tradeId: copy.tradeId!, name: '', cycleMonths: 1);

      final edited = upsertedTypes().single;
      expect(edited.updatedAt, now);
      expect(edited.updatedAt.isAfter(copy.updatedAt), isTrue);
    });

    test('copies a trade picked twice once', () async {
      await service.copyDefaults([TradeTemplate.gas, TradeTemplate.gas]);

      expect(upsertedTrades(), hasLength(1));
      expect(upsertedTypes(), hasLength(1));
    });

    test('writes nothing when nothing is picked', () async {
      await service.copyDefaults([]);

      verifyNever(() => trades.upsert(any()));
      verifyNever(() => serviceTypes.upsert(any()));
    });

    test('keeps what the user has and copies only the missing templates', () async {
      final trade = Trade(
        id: 't1',
        name: 'Moje kominy',
        template: TradeTemplate.chimney,
        createdAt: earlier,
        updatedAt: earlier,
      );
      final inspection = ServiceType(
        id: 's1',
        tradeId: 't1',
        name: 'Przegląd',
        cycleMonths: 6,
        template: ServiceTypeTemplate.chimneyInspection,
        isArchived: true,
        createdAt: earlier,
        updatedAt: earlier,
      );
      when(() => trades.findByTemplate(TradeTemplate.chimney)).thenAnswer((_) async => trade);
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.chimneyInspection),
      ).thenAnswer((_) async => inspection);

      await service.copyDefaults([TradeTemplate.chimney]);

      verifyNever(() => trades.upsert(any()));
      final copiedTypes = upsertedTypes();
      expect(copiedTypes.map((s) => s.template), [
        ServiceTypeTemplate.chimneySweepSolid,
        ServiceTypeTemplate.chimneySweepGas,
      ]);
      expect(copiedTypes.map((s) => s.tradeId), everyElement('t1'));
    });

    test('restores soft-deleted templates with the user values', () async {
      final trade = Trade(
        id: 't1',
        name: 'Gaz',
        template: TradeTemplate.gas,
        createdAt: earlier,
        updatedAt: earlier,
        deletedAt: earlier,
      );
      final check = ServiceType(
        id: 's1',
        name: 'Szczelność',
        cycleMonths: 24,
        template: ServiceTypeTemplate.gasInstallationCheck,
        createdAt: earlier,
        updatedAt: earlier,
        deletedAt: earlier,
      );
      when(() => trades.findByTemplate(TradeTemplate.gas)).thenAnswer((_) async => trade);
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.gasInstallationCheck),
      ).thenAnswer((_) async => check);

      await service.copyDefaults([TradeTemplate.gas]);

      final restoredTrades = upsertedTrades();
      final restoredTypes = upsertedTypes();
      // Later than the deletion, or the restore would lose to it.
      expect(restoredTrades.single.updatedAt.isAfter(trade.deletedAt!), isTrue);
      expect(restoredTypes.single.updatedAt.isAfter(check.deletedAt!), isTrue);
      expect(restoredTrades, [
        trade.copyWith(updatedAt: now, deletedAt: const Optional.empty()),
      ]);
      expect(restoredTypes, [
        check.copyWith(
          tradeId: const Optional('t1'),
          updatedAt: now,
          deletedAt: const Optional.empty(),
        ),
      ]);
    });

    test('restores rows ahead of the clock with a later updatedAt, each past its own', () async {
      final trade = Trade(
        id: 't1',
        template: TradeTemplate.gas,
        createdAt: earlier,
        updatedAt: now.add(const Duration(hours: 1)),
        deletedAt: earlier,
      );
      final check = ServiceType(
        id: 's1',
        cycleMonths: 12,
        template: ServiceTypeTemplate.gasInstallationCheck,
        createdAt: earlier,
        updatedAt: now.add(const Duration(hours: 2)),
        deletedAt: earlier,
      );
      when(() => trades.findByTemplate(TradeTemplate.gas)).thenAnswer((_) async => trade);
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.gasInstallationCheck),
      ).thenAnswer((_) async => check);

      await service.copyDefaults([TradeTemplate.gas]);

      const tick = Duration(milliseconds: 1);
      expect(upsertedTrades().single.updatedAt, trade.updatedAt.add(tick));
      expect(upsertedTypes().single.updatedAt, check.updatedAt.add(tick));
    });

    test('a restored type stays under a live trade and leaves a deleted one', () async {
      ServiceType deletedType(ServiceTypeTemplate template, String tradeId) => ServiceType(
        id: template.name,
        tradeId: tradeId,
        cycleMonths: 12,
        template: template,
        createdAt: earlier,
        updatedAt: earlier,
        deletedAt: earlier,
      );
      when(() => trades.find('mine')).thenAnswer(
        (_) async => Trade(id: 'mine', name: 'Moje', createdAt: earlier, updatedAt: earlier),
      );
      when(() => trades.find('gone')).thenAnswer(
        (_) async => Trade(
          id: 'gone',
          name: 'Stare',
          createdAt: earlier,
          updatedAt: earlier,
          deletedAt: earlier,
        ),
      );
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.chimneyInspection),
      ).thenAnswer((_) async => deletedType(ServiceTypeTemplate.chimneyInspection, 'mine'));
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.chimneySweepSolid),
      ).thenAnswer((_) async => deletedType(ServiceTypeTemplate.chimneySweepSolid, 'gone'));

      await service.copyDefaults([TradeTemplate.chimney]);

      final chimney = upsertedTrades().single;
      expect(upsertedTypes().take(2).map((s) => s.tradeId), ['mine', chimney.id]);
    });

    test('stops at the first failed write and rethrows it to roll back', () async {
      when(
        () => serviceTypes.upsert(
          any(that: isA<ServiceType>().having((s) => s.cycleMonths, 'cycleMonths', 3)),
        ),
      ).thenThrow(StateError('disk full'));

      await expectLater(
        service.copyDefaults([TradeTemplate.chimney, TradeTemplate.gas]),
        throwsStateError,
      );

      expect(upsertedTrades().map((t) => t.template), [TradeTemplate.chimney]);
      expect(upsertedTypes().map((s) => s.template), [
        ServiceTypeTemplate.chimneyInspection,
        ServiceTypeTemplate.chimneySweepSolid,
      ]);
    });
  });

  group('addTrade', () {
    test('adds the trimmed custom name after the last trade', () async {
      when(trades.watchAll).thenAnswer(
        (_) => Stream.value([
          Trade(id: 't1', template: TradeTemplate.chimney, createdAt: earlier, updatedAt: earlier),
          Trade(id: 't2', name: 'Moje', sortOrder: 4, createdAt: earlier, updatedAt: earlier),
        ]),
      );

      await service.addTrade('  Wentylacja ');

      final added = upsertedTrades().single;
      expect((added.name, added.template, added.sortOrder), ('Wentylacja', null, 5));
      expect((added.createdAt, added.updatedAt), (now, now));
      expect(added.id, isNotEmpty);
    });

    test('a trade added to an empty catalogue leaves room for the defaults', () async {
      when(trades.watchAll).thenAnswer((_) => Stream.value(const []));

      await service.addTrade('Wentylacja');

      // copyDefaults puts the defaults at their template index, so restored
      // later they still come first.
      expect(upsertedTrades().single.sortOrder, TradeTemplate.values.length);
    });

    test('rejects a blank name and writes nothing', () async {
      await expectLater(
        service.addTrade('   '),
        throwsA(
          isA<TradeValidationException>().having(
            (e) => e.error,
            'error',
            TradeValidationError.nameEmpty,
          ),
        ),
      );

      verifyNever(() => trades.upsert(any()));
    });
  });

  group('saveServiceType', () {
    final type = ServiceType(
      id: 'st',
      tradeId: 't1',
      name: 'Przegląd',
      cycleMonths: 12,
      createdAt: earlier,
      updatedAt: earlier,
    );
    final boiler = ServiceType(
      id: 'boiler',
      tradeId: 't1',
      cycleMonths: 12,
      template: ServiceTypeTemplate.boilerService,
      sortOrder: 4,
      createdAt: earlier,
      updatedAt: earlier,
    );
    Equipment item(String id, {DateTime? lastVisitAt, DateTime? nextDueAt}) => Equipment(
      id: id,
      clientId: 'c',
      serviceTypeId: 'st',
      lastVisitAt: lastVisitAt,
      nextDueAt: nextDueAt,
      createdAt: earlier,
      updatedAt: earlier,
    );
    Matcher validation(ServiceTypeValidationError error) =>
        throwsA(isA<ServiceTypeValidationException>().having((e) => e.error, 'error', error));

    setUp(() {
      when(() => serviceTypes.find('st')).thenAnswer((_) async => type);
      when(() => serviceTypes.find('boiler')).thenAnswer((_) async => boiler);
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value([boiler, type]));
    });

    test('adds a new type under the trade after the last one', () async {
      await service.saveServiceType(
        tradeId: 't2',
        name: ' Przegląd wentylacji ',
        cycleMonths: 24,
        defaultPriceGrosze: 25000,
        isArchived: true,
      );

      final added = upsertedTypes().single;
      expect(
        (added.tradeId, added.name, added.template, added.cycleMonths, added.sortOrder),
        ('t2', 'Przegląd wentylacji', null, 24, 5),
      );
      expect((added.defaultPriceGrosze, added.isArchived), (25000, true));
      expect((added.createdAt, added.updatedAt), (now, now));
      verifyNever(() => equipment.findByServiceType(any()));
    });

    test('a type added to an empty catalogue leaves room for the defaults', () async {
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const []));

      await service.saveServiceType(tradeId: 't2', name: 'Wentylacja', cycleMonths: 12);

      expect(upsertedTypes().single.sortOrder, ServiceTypeTemplate.values.length);
    });

    test('a new type needs a name', () async {
      await expectLater(
        service.saveServiceType(tradeId: 't1', name: ' ', cycleMonths: 12),
        validation(ServiceTypeValidationError.nameEmpty),
      );

      verifyNever(() => serviceTypes.upsert(any()));
    });

    test('rejects a cycle below one month before reading anything', () async {
      await expectLater(
        service.saveServiceType(id: 'st', tradeId: 't1', name: 'Przegląd', cycleMonths: 0),
        validation(ServiceTypeValidationError.cycleBelowOne),
      );

      expect(transaction.runs, 0);
      verifyNever(() => serviceTypes.find(any()));
    });

    test('accepts a ten-year cycle and rejects a longer one', () async {
      when(() => equipment.findByServiceType('st')).thenAnswer((_) async => []);

      await service.saveServiceType(
        id: 'st',
        tradeId: 't1',
        name: 'Przegląd',
        cycleMonths: ServiceType.maxCycleMonths,
      );
      await expectLater(
        service.saveServiceType(
          tradeId: 't1',
          name: 'Przegląd',
          cycleMonths: ServiceType.maxCycleMonths + 1,
        ),
        validation(ServiceTypeValidationError.cycleTooLong),
      );

      expect(upsertedTypes().single.cycleMonths, 120);
    });

    test('renames, prices and archives without touching the due dates', () async {
      await service.saveServiceType(
        id: 'st',
        tradeId: 't1',
        name: ' Kocioł ',
        cycleMonths: 12,
        defaultPriceGrosze: 18050,
        isArchived: true,
      );

      expect(transaction.runs, 1);
      expect(
        upsertedTypes().single,
        type.copyWith(
          name: const Optional('Kocioł'),
          defaultPriceGrosze: const Optional(18050),
          isArchived: true,
          updatedAt: now,
        ),
      );
      verifyNever(() => equipment.findByServiceType(any()));
    });

    test('stamps an edit past a row that is ahead of the clock', () async {
      final ahead = now.add(const Duration(hours: 1));
      when(
        () => serviceTypes.find('st'),
      ).thenAnswer((_) async => type.copyWith(updatedAt: ahead));

      await service.saveServiceType(id: 'st', tradeId: 't1', name: 'Kocioł', cycleMonths: 12);

      expect(upsertedTypes().single.updatedAt, ahead.add(const Duration(milliseconds: 1)));
    });

    test('a blank name on a default brings its localized name back', () async {
      when(
        () => serviceTypes.find('boiler'),
      ).thenAnswer((_) async => boiler.copyWith(name: const Optional('Kocioł')));

      await service.saveServiceType(id: 'boiler', tradeId: 't1', name: '', cycleMonths: 12);

      expect(upsertedTypes().single, boiler.copyWith(updatedAt: now));
    });

    test('a type without a default keeps a name', () async {
      await expectLater(
        service.saveServiceType(id: 'st', tradeId: 't1', name: '  ', cycleMonths: 12),
        validation(ServiceTypeValidationError.nameEmpty),
      );

      verifyNever(() => serviceTypes.upsert(any()));
    });

    test('a new cycle moves the due dates of its equipment in one transaction', () async {
      final visited = item(
        'visited',
        lastVisitAt: DateTime.utc(2026, 1, 31),
        nextDueAt: DateTime.utc(2027, 1, 31),
      );
      final never = item('never');
      when(() => equipment.findByServiceType('st')).thenAnswer((_) async => [visited, never]);
      when(() => visits.lastDoneAt('visited')).thenAnswer((_) async => DateTime.utc(2026, 1, 31));
      when(() => visits.lastDoneAt('never')).thenAnswer((_) async => null);

      await service.saveServiceType(id: 'st', tradeId: 't1', name: 'Przegląd', cycleMonths: 1);

      expect(transaction.runs, 1);
      expect(upsertedTypes().single, type.copyWith(cycleMonths: 1, updatedAt: now));
      final saved = verify(() => equipment.upsert(captureAny())).captured.cast<Equipment>();
      expect(saved.single.id, 'visited');
      expect(saved.single.nextDueAt, DateTime.utc(2026, 2, 28));
      expect(saved.single.updatedAt, now);
    });

    test('writes nothing when nothing changed', () async {
      await service.saveServiceType(id: 'st', tradeId: 't1', name: 'Przegląd', cycleMonths: 12);

      verifyNever(() => serviceTypes.upsert(any()));
      verifyNever(() => equipment.findByServiceType(any()));
    });

    test('throws for an unknown service type', () async {
      when(() => serviceTypes.find('x')).thenAnswer((_) async => null);

      await expectLater(
        service.saveServiceType(id: 'x', tradeId: 't1', name: 'X', cycleMonths: 6),
        throwsA(isA<ServiceTypeNotFoundException>()),
      );
    });
  });

  test('watchTrades passes through to the repository', () async {
    final trade = Trade(id: 't', name: 'Mine', createdAt: now, updatedAt: now);
    when(trades.watchAll).thenAnswer((_) => Stream.value([trade]));

    expect(await service.watchTrades().first, [trade]);
  });

  test('watchServiceTypes passes through to the repository', () async {
    final type = ServiceType(id: 's', name: 'Mine', cycleMonths: 6, createdAt: now, updatedAt: now);
    when(serviceTypes.watchAll).thenAnswer((_) => Stream.value([type]));

    expect(await service.watchServiceTypes().first, [type]);
  });

  group('isUntouched (S22)', () {
    final type = ServiceType(
      id: 's',
      template: ServiceTypeTemplate.boilerService,
      cycleMonths: 12,
      createdAt: now,
      updatedAt: now,
    );

    setUp(() => when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const [])));

    test('is true with no type, no default and no purged default', () async {
      expect(await service.isUntouched(), isTrue);
    });

    test('is false with a live type', () async {
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value([type]));

      expect(await service.isUntouched(), isFalse);
    });

    test('is false with only a soft-deleted default', () async {
      when(
        () => serviceTypes.findByTemplate(ServiceTypeTemplate.boilerService),
      ).thenAnswer((_) async => type.copyWith(deletedAt: Optional(now)));

      expect(await service.isUntouched(), isFalse);
    });

    test('is false with only a purged default id', () async {
      syncState.values[SyncStateKey.purgedDefaultIds] = '["$chimneyInspectionId"]';

      expect(await service.isUntouched(), isFalse);
    });
  });

  test('a copy that throws leaves needsOnboarding set', () async {
    status.status = const SyncStatus(needsOnboarding: true);
    when(() => trades.upsert(any())).thenThrow(StateError('disk'));

    await expectLater(service.copyDefaults([TradeTemplate.gas]), throwsStateError);

    expect(status.status.needsOnboarding, isTrue);
  });

  group('ensureDefaults', () {
    test('copies the whole catalogue when the user has no service type', () async {
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const []));

      await service.ensureDefaults();

      final copiedTrades = upsertedTrades();
      expect(copiedTrades.map((t) => t.template), TradeTemplate.values);
      expect(copiedTrades.map((t) => (t.createdAt, t.updatedAt)), everyElement((now, copiedAt)));
      expect(
        upsertedTypes().map((s) => (s.createdAt, s.updatedAt)),
        everyElement((now, copiedAt)),
      );
    });

    test('leaves an existing catalogue alone', () async {
      when(serviceTypes.watchAll).thenAnswer(
        (_) => Stream.value([
          ServiceType(id: 's', name: 'Mine', cycleMonths: 6, createdAt: now, updatedAt: now),
        ]),
      );

      await service.ensureDefaults();

      verifyNever(() => trades.upsert(any()));
      verifyNever(() => serviceTypes.upsert(any()));
    });

    test('leaves deleted defaults deleted: the user removed them', () async {
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const []));
      when(() => serviceTypes.findByTemplate(ServiceTypeTemplate.boilerService)).thenAnswer(
        (_) async => ServiceType(
          id: 's',
          cycleMonths: 12,
          template: ServiceTypeTemplate.boilerService,
          createdAt: now,
          updatedAt: now,
          deletedAt: now,
        ),
      );

      await service.ensureDefaults();

      verifyNever(() => trades.upsert(any()));
      verifyNever(() => serviceTypes.upsert(any()));
    });

    test('leaves purged defaults gone: the user deleted them a month ago', () async {
      session.session = const UserSession(userId: userId);
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';
      syncState.values[SyncStateKey.purgedDefaultIds] = '["$chimneyInspectionId"]';
      when(serviceTypes.watchAll).thenAnswer((_) => Stream.value(const []));

      await service.ensureDefaults();

      verifyNever(() => trades.upsert(any()));
      verifyNever(() => serviceTypes.upsert(any()));
    });
  });

  group('recordPurged', () {
    test("keeps only the account's default ids, once each", () async {
      session.session = const UserSession(userId: userId);

      await service.recordPurged([chimneyInspectionId, 'not-a-default', chimneyTradeId]);
      await service.recordPurged([chimneyInspectionId]);

      expect(
        syncState.values[SyncStateKey.purgedDefaultIds],
        '["$chimneyInspectionId","$chimneyTradeId"]',
      );
    });

    test('records nothing signed out or for ids that are not defaults', () async {
      await service.recordPurged([chimneyInspectionId]);
      session.session = const UserSession(userId: userId);
      await service.recordPurged(['0b5a6c1e-2f3d-4e5f-8a9b-0c1d2e3f4a5b']);

      expect(syncState.values, isNot(contains(SyncStateKey.purgedDefaultIds)));
    });

    test('a default copied again after its purge takes a fresh id', () async {
      session.session = const UserSession(userId: userId);
      syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';
      await service.recordPurged([chimneyInspectionId]);

      await service.copyDefaults([TradeTemplate.chimney]);

      final typeIds = {for (final t in upsertedTypes()) t.template: t.id};
      expect(typeIds[ServiceTypeTemplate.chimneyInspection], isNot(chimneyInspectionId));
      expect(Uuid.isValidUUID(fromString: typeIds[ServiceTypeTemplate.chimneyInspection]!), isTrue);
      // The others keep their deterministic ids.
      expect(upsertedTrades().single.id, chimneyTradeId);
    });
  });

  test('recordPurged: a default trade copied again after its purge takes a fresh id', () async {
    session.session = const UserSession(userId: userId);
    syncState.values[SyncStateKey.lastPulledAt] = '2026-12-03T10:00:00.000Z';
    await service.recordPurged([chimneyTradeId]);

    await service.copyDefaults([TradeTemplate.chimney]);

    expect(upsertedTrades().single.id, isNot(chimneyTradeId));
    final typeIds = {for (final t in upsertedTypes()) t.template: t.id};
    expect(typeIds[ServiceTypeTemplate.chimneyInspection], chimneyInspectionId);
  });

  group('recreateServiceTypes', () {
    const purgedId = '0b5a6c1e-2f3d-4e5f-8a9b-0c1d2e3f4a5b';
    // Computed outside Dart: uuid5(UUID(purgedId), 'recreated').
    const copyId = '443778fd-bbce-5bb4-be47-8ae50206db62';
    final purged = ServiceType(
      id: purgedId,
      cycleMonths: 3,
      tradeId: 't1',
      defaultPriceGrosze: 15000,
      template: ServiceTypeTemplate.chimneySweepSolid,
      sortOrder: 1,
      isArchived: true,
      createdAt: earlier,
      updatedAt: earlier,
      deletedAt: earlier,
    );
    final live = Equipment(
      id: 'e1',
      clientId: 'c1',
      serviceTypeId: purgedId,
      createdAt: earlier,
      updatedAt: earlier,
    );
    final deleted = Equipment(
      id: 'e2',
      clientId: 'c1',
      serviceTypeId: purgedId,
      createdAt: earlier,
      updatedAt: earlier,
      deletedAt: earlier,
    );

    setUp(() {
      when(() => serviceTypes.find(any())).thenAnswer((_) async => null);
      when(() => serviceTypes.find(purgedId)).thenAnswer((_) async => purged);
      when(
        () => equipment.findByServiceType(purgedId, includeDeleted: true),
      ).thenAnswer((_) async => [live, deleted]);
      when(() => equipment.find(any())).thenAnswer((_) async => null);
    });

    test('makes a live copy without the template and moves every equipment row to it', () async {
      await service.recreateServiceTypes([purgedId]);

      expect(
        upsertedTypes().single,
        ServiceType(
          id: copyId,
          name: 'Nazwa chimneySweepSolid',
          cycleMonths: 3,
          tradeId: 't1',
          defaultPriceGrosze: 15000,
          sortOrder: 1,
          isArchived: true,
          createdAt: earlier,
          updatedAt: now,
        ),
      );
      final moved = verify(() => equipment.upsert(captureAny())).captured.cast<Equipment>();
      expect(moved, [
        live.copyWith(serviceTypeId: copyId, updatedAt: now),
        deleted.copyWith(serviceTypeId: copyId, updatedAt: now),
      ]);
      expect(transaction.runs, 1);
    });

    test("keeps the user's name", () async {
      when(
        () => serviceTypes.find(purgedId),
      ).thenAnswer((_) async => purged.copyWith(name: const Optional('Czyszczenie')));

      await service.recreateServiceTypes([purgedId]);

      expect(upsertedTypes().single.name, 'Czyszczenie');
    });

    test('reuses a copy another phone made and only moves the equipment', () async {
      when(() => serviceTypes.find(copyId)).thenAnswer(
        (_) async => ServiceType(
          id: copyId,
          name: 'Przemianowana',
          cycleMonths: 3,
          createdAt: earlier,
          updatedAt: earlier,
        ),
      );

      await service.recreateServiceTypes([purgedId]);

      verifyNever(() => serviceTypes.upsert(any()));
      verify(() => equipment.upsert(any())).called(2);
    });

    test('a reused copy that was deleted comes back live', () async {
      final deletedCopy = ServiceType(
        id: copyId,
        name: 'Przemianowana',
        cycleMonths: 3,
        createdAt: earlier,
        updatedAt: earlier,
        deletedAt: earlier,
      );
      when(() => serviceTypes.find(copyId)).thenAnswer((_) async => deletedCopy);

      await service.recreateServiceTypes([purgedId]);

      expect(
        upsertedTypes().single,
        deletedCopy.copyWith(updatedAt: now, deletedAt: const Optional.empty()),
      );
    });

    test('a reused copy with another cycle moves the due dates of the equipment', () async {
      final copy = ServiceType(
        id: copyId,
        name: 'Przemianowana',
        cycleMonths: 6,
        createdAt: earlier,
        updatedAt: earlier,
      );
      when(() => serviceTypes.find(copyId)).thenAnswer((_) async => copy);
      when(
        () => equipment.find('e1'),
      ).thenAnswer((_) async => live.copyWith(serviceTypeId: copyId, updatedAt: now));
      when(() => visits.lastDoneAt('e1')).thenAnswer((_) async => DateTime.utc(2026, 9));

      await service.recreateServiceTypes([purgedId]);

      final saved = verify(() => equipment.upsert(captureAny())).captured.cast<Equipment>();
      expect(saved.last.nextDueAt, DateTime.utc(2027, 3));
    });

    test('the same cycle leaves the due dates alone', () async {
      await service.recreateServiceTypes([purgedId]);

      verifyNever(() => equipment.find(any()));
    });

    test('skips a type the phone does not hold', () async {
      await service.recreateServiceTypes(['1c6b7d2f-3a4e-4f60-9bac-1d2e3f4a5b6c']);

      verifyNever(() => serviceTypes.upsert(any()));
      verifyNever(() => equipment.upsert(any()));
    });

    test('stamps the reused copy and each moved row past their own', () async {
      DateTime ahead(int hours) => now.add(Duration(hours: hours));
      DateTime justAfter(int hours) => ahead(hours).add(const Duration(milliseconds: 1));
      when(() => serviceTypes.find(copyId)).thenAnswer(
        (_) async => ServiceType(
          id: copyId,
          name: 'Kopia',
          cycleMonths: 3,
          createdAt: earlier,
          updatedAt: ahead(1),
          deletedAt: earlier,
        ),
      );
      when(
        () => equipment.findByServiceType(purgedId, includeDeleted: true),
      ).thenAnswer(
        (_) async => [
          live.copyWith(updatedAt: ahead(2)),
          deleted.copyWith(updatedAt: ahead(3)),
        ],
      );

      await service.recreateServiceTypes([purgedId]);

      expect(upsertedTypes().single.updatedAt, justAfter(1));
      final moved = verify(() => equipment.upsert(captureAny())).captured.cast<Equipment>();
      expect(moved.map((e) => e.updatedAt), [justAfter(2), justAfter(3)]);
    });
  });
}
