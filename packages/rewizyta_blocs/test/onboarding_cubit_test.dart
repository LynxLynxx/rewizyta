import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockCatalogService() extends Mock implements CatalogService;

void main() {
  final now = DateTime.utc(2026);
  final chimney = Trade(id: 't1', template: TradeTemplate.chimney, createdAt: now, updatedAt: now);
  final own = Trade(id: 't2', name: 'Wentylacja', createdAt: now, updatedAt: now);

  late MockCatalogService catalogService;
  late OnboardingCubit cubit;
  late List<OnboardingSignal> signals;
  late List<Object> errors;

  setUp(() {
    catalogService = MockCatalogService();
    when(catalogService.watchTrades).thenAnswer((_) => Stream.value(const []));
    when(catalogService.ensureDefaults).thenAnswer((_) async {});
    when(() => catalogService.copyDefaults(any())).thenAnswer((_) async {});
    cubit = OnboardingCubit(catalogService);
    signals = [];
    errors = [];
    cubit.signalStream.listen(signals.add);
    cubit.errorStream.listen(errors.add);
  });

  tearDown(() => cubit.close());

  /// Lets the broadcast channels deliver.
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  void owns(List<Trade> trades) =>
      when(catalogService.watchTrades).thenAnswer((_) => Stream.value(trades));

  test('init reads the templates of the trades the user has', () async {
    owns([chimney, own]);
    expect(cubit.state, const OnboardingState());

    await cubit.init();

    expect(
      cubit.state,
      const OnboardingState(isLoading: false, ownedTrades: {TradeTemplate.chimney}),
    );
    expect(cubit.state.canSubmit, isTrue);
  });

  test('a failing init stops loading and goes to the error channel', () async {
    when(
      catalogService.watchTrades,
    ).thenAnswer((_) => Stream.error(const ServiceTypeNotFoundException('x')));

    await cubit.init();
    await flush();

    expect(cubit.state, const OnboardingState(isLoading: false));
    expect(errors.single, isA<LocalizedServiceTypeNotFoundException>());
  });

  test('toggleTrade picks and unpicks, and ignores an owned trade', () async {
    owns([chimney]);
    await cubit.init();

    cubit
      ..toggleTrade(TradeTemplate.gas)
      ..toggleTrade(TradeTemplate.boiler)
      ..toggleTrade(TradeTemplate.chimney);
    expect(cubit.state.pickedTrades, {TradeTemplate.gas, TradeTemplate.boiler});

    cubit.toggleTrade(TradeTemplate.gas);
    expect(cubit.state.pickedTrades, {TradeTemplate.boiler});
  });

  test('submit with nothing to show does nothing', () async {
    await cubit.init();
    expect(cubit.state.canSubmit, isFalse);

    await cubit.submit();
    await flush();

    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, isEmpty);
  });

  test('submit copies only the newly picked trades, then finishes', () async {
    owns([chimney]);
    await cubit.init();
    cubit.toggleTrade(TradeTemplate.gas);

    await cubit.submit();
    await flush();

    verify(() => catalogService.copyDefaults({TradeTemplate.gas})).called(1);
    verifyNever(catalogService.ensureDefaults);
    expect(signals, [OnboardingSignal.finished]);
  });

  test('submit with nothing newly picked copies nothing and finishes', () async {
    owns([chimney]);
    await cubit.init();

    await cubit.submit();
    await flush();

    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, [OnboardingSignal.finished]);
  });

  test('skip ensures the defaults, then finishes', () async {
    await cubit.init();

    await cubit.skip();
    await flush();

    verify(catalogService.ensureDefaults).called(1);
    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, [OnboardingSignal.finished]);
  });

  for (final (name, act) in [
    ('copyDefaults', (OnboardingCubit cubit) => cubit.submit()),
    ('ensureDefaults', (OnboardingCubit cubit) => cubit.skip()),
  ]) {
    test('a failing $name emits the error and does not finish', () async {
      when(
        () => catalogService.copyDefaults(any()),
      ).thenThrow(const CatalogNotSyncedException());
      when(catalogService.ensureDefaults).thenThrow(const CatalogNotSyncedException());
      await cubit.init();
      cubit.toggleTrade(TradeTemplate.gas);

      await act(cubit);
      await flush();

      expect(errors.single, isA<LocalizedCatalogNotSyncedException>());
      expect(signals, isEmpty);
      expect(cubit.state.isSaving, isFalse);
    });
  }

  test('a second submit or skip while saving does nothing', () async {
    final copy = Completer<void>();
    when(() => catalogService.copyDefaults(any())).thenAnswer((_) => copy.future);
    await cubit.init();
    cubit.toggleTrade(TradeTemplate.gas);

    final first = cubit.submit();
    expect(cubit.state.isSaving, isTrue);
    await cubit.submit();
    await cubit.skip();
    copy.complete();
    await first;
    await flush();

    verify(() => catalogService.copyDefaults(any())).called(1);
    verifyNever(catalogService.ensureDefaults);
    expect(signals, [OnboardingSignal.finished]);
  });

  test('while skip is pending, another skip, submit or toggle does nothing', () async {
    final ensure = Completer<void>();
    when(catalogService.ensureDefaults).thenAnswer((_) => ensure.future);
    owns([chimney]);
    await cubit.init();

    final first = cubit.skip();
    expect(cubit.state.isSaving, isTrue);
    await cubit.skip();
    await cubit.submit();
    cubit.toggleTrade(TradeTemplate.gas);
    expect(cubit.state.pickedTrades, isEmpty);
    ensure.complete();
    await first;
    await flush();

    verify(catalogService.ensureDefaults).called(1);
    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, [OnboardingSignal.finished]);
  });
}
