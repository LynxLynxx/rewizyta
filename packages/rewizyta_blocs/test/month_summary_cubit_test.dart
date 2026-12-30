import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockVisitsService() extends Mock implements VisitsService;

class MockEquipmentService() extends Mock implements EquipmentService;

class MockCatalogService() extends Mock implements CatalogService;

void main() {
  final stamp = DateTime.utc(2026);
  final today = DateTime.utc(2026, 11, 4);

  Visit visit(String id, DateTime doneAt, {int? price}) => Visit(
    id: id,
    clientId: 'c1',
    doneAt: doneAt,
    priceGrosze: price,
    createdAt: stamp,
    updatedAt: stamp,
  );

  late MockVisitsService visitsService;
  late MockEquipmentService equipmentService;
  late MockCatalogService catalogService;
  late StreamController<List<Visit>> visits;
  late StreamController<List<VisitItem>> items;
  late StreamController<List<Equipment>> equipment;
  late StreamController<List<ServiceType>> serviceTypes;

  MonthSummaryCubit build() =>
      MonthSummaryCubit(visitsService, equipmentService, catalogService, now: () => today);

  Future<MonthSummaryCubit> loaded(List<Visit> list) async {
    final cubit = build()..init();
    visits.add(list);
    items.add(const []);
    equipment.add(const []);
    serviceTypes.add(const []);
    await Future<void>.delayed(Duration.zero);
    return cubit;
  }

  setUp(() {
    visitsService = MockVisitsService();
    equipmentService = MockEquipmentService();
    catalogService = MockCatalogService();
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    visits = StreamController<List<Visit>>.broadcast();
    items = StreamController<List<VisitItem>>.broadcast();
    equipment = StreamController<List<Equipment>>.broadcast();
    serviceTypes = StreamController<List<ServiceType>>.broadcast();
    when(visitsService.watchAll).thenAnswer((_) => visits.stream);
    when(visitsService.watchAllItems).thenAnswer((_) => items.stream);
    when(equipmentService.watchAll).thenAnswer((_) => equipment.stream);
    when(catalogService.watchServiceTypes).thenAnswer((_) => serviceTypes.stream);
  });

  tearDown(() async {
    await visits.close();
    await items.close();
    await equipment.close();
    await serviceTypes.close();
  });

  test('is loading until all four streams have answered', () async {
    final cubit = build()..init();
    visits.add(const []);
    items.add(const []);
    equipment.add(const []);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ListStatus.loading);

    serviceTypes.add(const []);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ListStatus.ready);
    await cubit.close();
  });

  test('starts on the current month, with nothing to go back to when it has no visits', () async {
    final cubit = await loaded(const []);

    expect(cubit.state.summary?.month, DateTime.utc(2026, 11));
    expect(cubit.state.summary?.isEmpty, isTrue);
    expect(cubit.state.canGoPrevious, isFalse);
    expect(cubit.state.canGoNext, isFalse);
    await cubit.close();
  });

  test('the arrows walk between the earliest month with a visit and the current one', () async {
    final cubit = await loaded([
      visit('a', DateTime.utc(2026, 11, 2), price: 18000),
      visit('b', DateTime.utc(2026, 9, 20)),
    ]);

    expect(cubit.state.summary?.visits, 1);
    expect(cubit.state.canGoPrevious, isTrue);
    expect(cubit.state.canGoNext, isFalse);

    cubit.previous();
    expect(cubit.state.summary?.month, DateTime.utc(2026, 10));
    expect(cubit.state.summary?.isEmpty, isTrue);
    expect(cubit.state.canGoNext, isTrue);

    cubit.previous();
    expect(cubit.state.summary?.month, DateTime.utc(2026, 9));
    expect(cubit.state.summary?.visits, 1);
    expect(cubit.state.canGoPrevious, isFalse);

    cubit.previous();
    expect(cubit.state.summary?.month, DateTime.utc(2026, 9));

    cubit
      ..next()
      ..next();
    expect(cubit.state.summary?.month, DateTime.utc(2026, 11));
    expect(cubit.state.canGoNext, isFalse);

    cubit.next();
    expect(cubit.state.summary?.month, DateTime.utc(2026, 11));
    await cubit.close();
  });

  test('a visit saved while the screen is open moves the numbers', () async {
    final cubit = await loaded(const []);

    visits.add([visit('a', DateTime.utc(2026, 11, 4), price: 15000)]);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.summary?.visits, 1);
    expect(cubit.state.summary?.totalGrosze, 15000);
    await cubit.close();
  });

  test('a failing stream stops the loading and goes to the error channel', () async {
    final cubit = build()..init();
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);

    visits.addError(Exception('boom'));
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, const MonthSummaryState(status: ListStatus.failed));
    expect(errors, hasLength(1));
    await sub.cancel();
    await cubit.close();
  });

  test('an error after data keeps the numbers', () async {
    final cubit = await loaded([visit('a', DateTime.utc(2026, 11, 2))]);
    addTearDown(cubit.close);
    final errors = <Object>[];
    final sub = cubit.errorStream.listen(errors.add);
    addTearDown(sub.cancel);

    visits.addError(Exception('boom'));
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ListStatus.ready);
    expect(cubit.state.summary?.visits, 1);
    expect(errors, hasLength(1));
  });

  test('data after an error gives ready', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);
    visits.addError(Exception('boom'));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.status, ListStatus.failed);

    visits.add(const []);
    items.add(const []);
    equipment.add(const []);
    serviceTypes.add(const []);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ListStatus.ready);
    expect(cubit.state.summary, isNotNull);
  });
}
