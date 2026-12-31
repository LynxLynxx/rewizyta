import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockCatalogService() extends Mock implements CatalogService;

class MockProfileService() extends Mock implements ProfileService;

class MockAccountApi() extends Mock implements AccountApi;

class MockSyncService() extends Mock implements SyncService;

class MockSyncRepository() extends Mock implements SyncRepository;

class MockAccountService() extends Mock implements AccountService;

void main() {
  final now = DateTime.utc(2026);
  final chimney = Trade(id: 't1', template: TradeTemplate.chimney, createdAt: now, updatedAt: now);
  final own = Trade(id: 't2', name: 'Wentylacja', createdAt: now, updatedAt: now);

  final profile = Profile(
    userId: 'u1',
    businessName: 'Kominiarstwo Testowe',
    ownerName: 'Anna',
    phone: '+48601234567',
    smsTemplate: 'Szablon {firma}',
    reminderOffsetsDays: const [30, 7],
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 4,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: now,
    updatedAt: now,
  );

  late MockCatalogService catalogService;
  late MockProfileService profileService;
  late MockAccountService accountService;
  late OnboardingCubit cubit;
  late List<OnboardingSignal> signals;
  late List<Object> errors;

  setUp(() {
    catalogService = MockCatalogService();
    when(catalogService.watchTrades).thenAnswer((_) => Stream.value(const []));
    when(catalogService.ensureDefaults).thenAnswer((_) async {});
    when(() => catalogService.copyDefaults(any())).thenAnswer((_) async {});
    profileService = MockProfileService();
    when(profileService.watch).thenAnswer((_) => Stream.value(null));
    accountService = MockAccountService();
    cubit = OnboardingCubit(catalogService, profileService, accountService);
    signals = [];
    errors = [];
    cubit.signalStream.listen(signals.add);
    cubit.errorStream.listen(errors.add);
  });

  tearDown(() => cubit.close());

  void has(Profile? value) => when(profileService.watch).thenAnswer((_) => Stream.value(value));

  Future<Profile> save() => profileService.save(
    businessName: any(named: 'businessName'),
    ownerName: any(named: 'ownerName'),
    phone: any(named: 'phone'),
    smsTemplate: any(named: 'smsTemplate'),
    reminderOffsetsDays: any(named: 'reminderOffsetsDays'),
    workStart: any(named: 'workStart'),
    workEnd: any(named: 'workEnd'),
    slotsPerDay: any(named: 'slotsPerDay'),
    slotMinutes: any(named: 'slotMinutes'),
    travelSpeedKmh: any(named: 'travelSpeedKmh'),
    home: any(named: 'home'),
  );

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

    expect(cubit.state, const OnboardingState(isLoading: false, tradesFailed: true));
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

  test('submit copies only the newly picked trades, then asks for the source', () async {
    owns([chimney]);
    await cubit.init();
    cubit.toggleTrade(TradeTemplate.gas);

    await cubit.submit();
    await flush();

    verify(() => catalogService.copyDefaults({TradeTemplate.gas})).called(1);
    verifyNever(catalogService.ensureDefaults);
    expect(signals, isEmpty);
    expect(
      cubit.state,
      const OnboardingState(
        isLoading: false,
        ownedTrades: {TradeTemplate.chimney, TradeTemplate.gas},
        step: OnboardingStep.source,
      ),
    );
  });

  test('submit with nothing newly picked copies nothing and goes on', () async {
    owns([chimney]);
    await cubit.init();

    await cubit.submit();
    await flush();

    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, isEmpty);
    expect(cubit.state.step, OnboardingStep.source);
  });

  test('selectSource picks, and back keeps the pick and the owned trades', () async {
    await cubit.init();
    cubit.toggleTrade(TradeTemplate.gas);
    await cubit.submit();
    expect(cubit.state.source, OnboardingSource.contacts);

    cubit.selectSource(OnboardingSource.manual);
    expect(cubit.state.source, OnboardingSource.manual);

    cubit.back();
    expect(cubit.state.step, OnboardingStep.profile);
    expect(cubit.state.source, OnboardingSource.manual);
    expect(cubit.state.ownedTrades, {TradeTemplate.gas});
    expect(cubit.state.canSubmit, isTrue);

    await cubit.submit();
    expect(cubit.state.step, OnboardingStep.source);
    verify(() => catalogService.copyDefaults({TradeTemplate.gas})).called(1);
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
      expect(cubit.state.step, OnboardingStep.profile);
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
    expect(signals, isEmpty);
    expect(cubit.state.step, OnboardingStep.source);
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

  test('after a failed trades read nothing can be picked or started, but skip works', () async {
    final trades = StreamController<List<Trade>>.broadcast();
    addTearDown(trades.close);
    when(catalogService.watchTrades).thenAnswer((_) => trades.stream);
    has(profile);
    final init = cubit.init();
    // Picked while the read was still running.
    cubit.toggleTrade(TradeTemplate.boiler);
    trades.addError(const ServiceTypeNotFoundException('x'));
    await init;

    cubit.toggleTrade(TradeTemplate.gas);
    expect(cubit.state.pickedTrades, isEmpty);
    expect(cubit.state.canSubmit, isFalse);
    // The flag alone blocks it, picked trades or not.
    expect(cubit.state.copyWith(pickedTrades: {TradeTemplate.gas}).canSubmit, isFalse);
    await cubit.submit();
    verifyNever(() => catalogService.copyDefaults(any()));

    await cubit.skip();
    await flush();
    verify(catalogService.ensureDefaults).called(1);
    verifyNever(save);
    expect(signals, [OnboardingSignal.finished]);
  });

  test('init fills the fields from the profile, with the phone formatted', () async {
    has(profile);

    await cubit.init();

    expect(
      cubit.state,
      OnboardingState(
        isLoading: false,
        hasProfile: true,
        businessName: 'Kominiarstwo Testowe',
        ownerName: 'Anna',
        phone: formatPhone('+48601234567'),
      ),
    );
  });

  test('a failing profile read leaves the fields out but not the trades', () async {
    owns([chimney]);
    when(profileService.watch).thenAnswer((_) => Stream.error(const ProfileNotFoundException()));

    await cubit.init();
    await flush();

    expect(cubit.state.hasProfile, isFalse);
    expect(cubit.state.canSubmit, isTrue);
    expect(errors, hasLength(1));
  });

  test('submit saves the typed values over the profile as it is now, then copies', () async {
    has(profile);
    when(save).thenAnswer((_) async => profile);
    await cubit.init();
    cubit
      ..update(businessName: 'Nowa firma', ownerName: 'Ewa', phone: '601 234 567')
      ..toggleTrade(TradeTemplate.gas);
    // A pull changed the profile while the screen was open.
    has(
      Profile(
        userId: 'u1',
        smsTemplate: 'Nowy szablon',
        reminderOffsetsDays: const [14],
        smsBalance: 0,
        timezone: 'Europe/Warsaw',
        workStart: '09:30:00',
        workEnd: '17:45:00',
        slotsPerDay: 5,
        slotMinutes: 45,
        travelSpeedKmh: 50,
        routeMode: RouteMode.nearestNeighbour,
        homeLat: 50,
        homeLng: 20,
        createdAt: now,
        updatedAt: now,
      ),
    );

    await cubit.submit();
    await flush();

    verifyInOrder([
      () => profileService.save(
        businessName: 'Nowa firma',
        ownerName: 'Ewa',
        phone: '601 234 567',
        smsTemplate: 'Nowy szablon',
        reminderOffsetsDays: [14],
        workStart: '09:30',
        workEnd: '17:45',
        slotsPerDay: 5,
        slotMinutes: 45,
        travelSpeedKmh: 50,
        home: (lat: 50, lng: 20),
      ),
      () => catalogService.copyDefaults({TradeTemplate.gas}),
    ]);
    expect(cubit.state.step, OnboardingStep.promo);
  });

  test('all three fields may stay blank', () async {
    has(profile);
    when(save).thenAnswer((_) async => profile);
    owns([chimney]);
    await cubit.init();
    cubit.update(businessName: '', ownerName: '', phone: '');

    await cubit.submit();
    await flush();

    verify(save).called(1);
    expect(cubit.state.step, OnboardingStep.promo);
  });

  test('an invalid phone stays on the field until the next edit', () async {
    has(profile);
    when(save).thenThrow(const ProfileValidationException(ProfileValidationError.phoneInvalid));
    await cubit.init();
    cubit
      ..update(ownerName: 'Ewa')
      ..toggleTrade(TradeTemplate.gas);

    await cubit.submit();
    await flush();

    expect(cubit.state.error, ProfileValidationError.phoneInvalid);
    expect(cubit.state.isSaving, isFalse);
    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, isEmpty);
    expect(errors, isEmpty);

    cubit.update(phone: '601 234 567');
    expect(cubit.state.error, isNull);
  });

  test('a verdict with no field here goes to the error channel', () async {
    has(profile);
    when(save).thenThrow(const ProfileValidationException(ProfileValidationError.hoursInvalid));
    await cubit.init();
    cubit
      ..update(ownerName: 'Ewa')
      ..toggleTrade(TradeTemplate.gas);

    await cubit.submit();
    await flush();

    expect(cubit.state.error, isNull);
    expect(cubit.state.isSaving, isFalse);
    expect(errors, hasLength(1));
    verifyNever(() => catalogService.copyDefaults(any()));
    expect(signals, isEmpty);
  });

  test('without a profile submit never saves it', () async {
    await cubit.init();
    cubit.toggleTrade(TradeTemplate.gas);

    await cubit.submit();
    await flush();

    verifyNever(save);
    expect(cubit.state.step, OnboardingStep.source);
  });

  test('a profile gone by submit goes to the error channel and copies nothing', () async {
    has(profile);
    await cubit.init();
    cubit
      ..update(ownerName: 'Ewa')
      ..toggleTrade(TradeTemplate.gas);
    has(null);

    await cubit.submit();
    await flush();

    verifyNever(save);
    verifyNever(() => catalogService.copyDefaults(any()));
    expect(errors, hasLength(1));
    expect(signals, isEmpty);
    expect(cubit.state.isSaving, isFalse);
  });

  test('skip never saves the profile', () async {
    has(profile);
    await cubit.init();
    cubit.update(businessName: 'Nowa firma');

    await cubit.skip();
    await flush();

    verifyNever(save);
    expect(signals, [OnboardingSignal.finished]);
  });

  final paidUntil = DateTime.utc(2027, 3, 31);
  const code = 'rewi 2222 2222';

  /// On the promo step, with [typed] in the field.
  Future<void> onPromo([String typed = code]) async {
    has(profile);
    when(save).thenAnswer((_) async => profile);
    owns([chimney]);
    await cubit.init();
    await cubit.submit();
    cubit.update(promoCode: typed);
  }

  test(
    'S259: with a profile there are three steps, and submit, next and back go by them',
    () async {
      has(profile);
      when(save).thenAnswer((_) async => profile);
      owns([chimney]);
      await cubit.init();
      expect(cubit.state.steps, OnboardingStep.values);

      cubit.back();
      expect(cubit.state.step, OnboardingStep.profile);
      await cubit.submit();
      expect(cubit.state.step, OnboardingStep.promo);
      cubit.next();
      expect(cubit.state.step, OnboardingStep.source);
      cubit.next();
      expect(cubit.state.step, OnboardingStep.source);
      cubit.back();
      expect(cubit.state.step, OnboardingStep.promo);
      cubit.back();
      expect(cubit.state.step, OnboardingStep.profile);
      verifyZeroInteractions(accountService);
    },
  );

  test('S259: without a profile there are two steps', () async {
    owns([chimney]);
    await cubit.init();
    expect(cubit.state.steps, [OnboardingStep.profile, OnboardingStep.source]);

    await cubit.submit();
    expect(cubit.state.step, OnboardingStep.source);
    cubit.back();
    expect(cubit.state.step, OnboardingStep.profile);
    cubit.next();
    expect(cubit.state.step, OnboardingStep.source);
  });

  test('S260: success keeps the date the service returned, and is not sent again', () async {
    when(() => accountService.redeemPromo(any())).thenAnswer((_) async => paidUntil);
    await onPromo();

    await cubit.redeem();

    expect(cubit.state.promo, PromoRedeemed(paidUntil));
    expect(cubit.state.isSaving, isFalse);
    // A profile edit on the way back does not bring the field back.
    cubit
      ..back()
      ..update(phone: '601 234 567')
      ..next();
    await cubit.redeem();
    expect(cubit.state.promo, PromoRedeemed(paidUntil));
    verify(() => accountService.redeemPromo(code)).called(1);
  });

  for (final refusal in PromoRefusal.values) {
    test('S260: ${refusal.name} stays under the field until the code is edited', () async {
      when(() => accountService.redeemPromo(any())).thenThrow(PromoRefusedException(refusal));
      await onPromo();

      await cubit.redeem();
      await flush();

      expect(cubit.state.promo, PromoRefused(refusal));
      expect(cubit.state.promoCode, code);
      expect(cubit.state.isSaving, isFalse);
      expect(errors, isEmpty);
      cubit.update(phone: '601 234 567');
      expect(cubit.state.promo, PromoRefused(refusal));
      cubit.update(promoCode: 'rewi 3333');
      expect(cubit.state.promo, const PromoTyping());
    });
  }

  test('S260: a blank code and a call on another step send nothing', () async {
    await onPromo('   ');
    expect(cubit.state.canRedeem, isFalse);
    await cubit.redeem();

    cubit
      ..update(promoCode: code)
      ..next();
    await cubit.redeem();

    verifyZeroInteractions(accountService);
  });

  test('S260: while a call runs a second one, next and back do nothing', () async {
    final call = Completer<DateTime>();
    when(() => accountService.redeemPromo(any())).thenAnswer((_) => call.future);
    await onPromo();

    final first = cubit.redeem();
    expect(cubit.state.isSaving, isTrue);
    await cubit.redeem();
    cubit
      ..next()
      ..back();
    expect(cubit.state.step, OnboardingStep.promo);
    call.complete(paidUntil);
    await first;

    verify(() => accountService.redeemPromo(any())).called(1);
    expect(cubit.state.promo, PromoRedeemed(paidUntil));
  });

  for (final (name, answer) in [
    ('a date', (Completer<DateTime> call) => call.complete(DateTime.utc(2027))),
    (
      'a refusal',
      (Completer<DateTime> call) =>
          call.completeError(const PromoRefusedException(PromoRefusal.codeUsed)),
    ),
  ]) {
    test('S260: $name after close() changes nothing', () async {
      final call = Completer<DateTime>();
      when(() => accountService.redeemPromo(any())).thenAnswer((_) => call.future);
      await onPromo();
      final redeem = cubit.redeem();

      await cubit.close();
      answer(call);
      await redeem;

      expect(cubit.state.promo, const PromoTyping());
    });
  }

  test('S261: a failed call goes to the error channel and the code can be sent again', () async {
    when(
      () => accountService.redeemPromo(any()),
    ).thenThrow(const AccountFailedException(AccountFailure.server));
    await onPromo();

    await cubit.redeem();
    await flush();

    expect(errors.single, isA<LocalizedAccountFailedException>());
    expect(cubit.state.promoCode, code);
    expect(cubit.state.promo, const PromoTyping());
    expect(cubit.state.canRedeem, isTrue);
    await cubit.redeem();
    verify(() => accountService.redeemPromo(code)).called(2);
  });

  for (final (name, sync, waited) in [
    ('a sync that hangs', () => Completer<void>().future, const Duration(seconds: 15)),
    ('a sync without a connection', Future<void>.value, Duration.zero),
  ]) {
    test('$name: the code is not sent, the lock is released, the code stays', () async {
      final api = MockAccountApi();
      final syncService = MockSyncService();
      when(syncService.sync).thenAnswer((_) => sync());
      when(
        () => syncService.status,
      ).thenReturn(const SyncStatus(lastError: SyncFailure.offline));
      await cubit.close();
      cubit = OnboardingCubit(
        catalogService,
        profileService,
        AccountServiceImpl(api, syncService, MockSyncRepository()),
      );
      cubit.errorStream.listen(errors.add);
      await onPromo();

      fakeAsync((async) {
        unawaited(cubit.redeem());
        if (waited > Duration.zero) {
          async.elapse(waited - const Duration(seconds: 1));
          expect(cubit.state.isSaving, isTrue);
        }
        async
          ..elapse(const Duration(seconds: 1))
          ..flushMicrotasks();

        expect(cubit.state.isSaving, isFalse);
        expect(cubit.state.promoCode, code);
        expect(cubit.state.canRedeem, isTrue);
        expect(errors.single, isA<LocalizedAccountFailedException>());
      });
      verifyNever(() => api.redeemPromo(any()));
    });
  }

  test('unchanged details are not saved again, a change is saved once', () async {
    await onPromo();
    verifyNever(save);

    cubit.back();
    await cubit.submit();
    verifyNever(save);
    expect(cubit.state.step, OnboardingStep.promo);

    cubit
      ..back()
      ..update(ownerName: 'Ewa');
    await cubit.submit();
    cubit.back();
    await cubit.submit();

    verify(save).called(1);
    expect(cubit.state.step, OnboardingStep.promo);
  });

  test('S264: toString holds neither the code nor the typed details', () async {
    await onPromo();

    final text = cubit.state.toString();

    for (final secret in [code, '601', 'Kominiarstwo Testowe', 'Anna']) {
      expect(text, isNot(contains(secret)));
    }
  });
}
