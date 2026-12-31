import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockCatalogService() extends Mock implements CatalogService;

class MockProfileService() extends Mock implements ProfileService;

class MockAccountService() extends Mock implements AccountService;

class MockCallerCardRoleService() extends Mock implements CallerCardRoleService;

class MockContactsService() extends Mock implements ContactsService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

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
  late MockCallerCardRoleService role;
  late MockContactsService contacts;
  late MockAnalyticsConsentService consent;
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
    role = MockCallerCardRoleService();
    when(role.access).thenAnswer((_) async => CallerCardAccess.unsupported);
    when(role.openSettings).thenAnswer((_) async {});
    contacts = MockContactsService();
    when(contacts.requestPermission).thenAnswer((_) async => true);
    consent = MockAnalyticsConsentService();
    when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
    when(() => consent.setGranted(granted: any(named: 'granted'))).thenAnswer((_) async {});
    cubit = OnboardingCubit(
      catalogService,
      profileService,
      accountService,
      role,
      contacts,
      consent,
    );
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
      expect(cubit.state.steps, [
        OnboardingStep.profile,
        OnboardingStep.promo,
        OnboardingStep.source,
      ]);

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

  void phone(CallerCardAccess access) => when(role.access).thenAnswer((_) async => access);

  void answers(CallerCardAccess access) => when(role.request).thenAnswer((_) async => access);

  for (final hasProfile in [true, false]) {
    for (final hasCard in [true, false]) {
      test('S284: profile $hasProfile, card $hasCard: next and back follow the steps', () async {
        has(hasProfile ? profile : null);
        when(save).thenAnswer((_) async => profile);
        owns([chimney]);
        phone(hasCard ? CallerCardAccess.off : CallerCardAccess.unsupported);
        await cubit.init();
        final steps = [
          OnboardingStep.profile,
          if (hasProfile) OnboardingStep.promo,
          if (hasCard) OnboardingStep.callerCard,
          OnboardingStep.source,
        ];
        expect(cubit.state.steps, steps);

        await cubit.submit();
        expect(cubit.state.step, steps[1]);
        cubit.back();
        final forward = [cubit.state.step];
        for (var i = 1; i < steps.length; i++) {
          cubit.next();
          forward.add(cubit.state.step);
        }
        expect(forward, steps);
        final backward = [cubit.state.step];
        for (var i = 1; i < steps.length; i++) {
          cubit.back();
          backward.add(cubit.state.step);
        }
        expect(backward, steps.reversed);
        verifyNever(role.request);
        verifyNever(contacts.requestPermission);
      });
    }
  }

  test('S284: the access is in before loading ends, after a failed trades read too', () async {
    when(
      catalogService.watchTrades,
    ).thenAnswer((_) => Stream.error(const ServiceTypeNotFoundException('x')));
    final read = Completer<CallerCardAccess>();
    when(role.access).thenAnswer((_) => read.future);

    final init = cubit.init();
    await flush();
    expect(cubit.state.isLoading, isTrue);
    read.complete(CallerCardAccess.off);
    await init;

    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
  });

  test('S284: with trades and a profile too, the access is in before loading ends', () async {
    owns([chimney]);
    has(profile);
    final read = Completer<CallerCardAccess>();
    when(role.access).thenAnswer((_) => read.future);

    final init = cubit.init();
    await flush();
    expect(cubit.state.isLoading, isTrue);
    read.complete(CallerCardAccess.off);
    await init;

    expect(cubit.state.isLoading, isFalse);
    expect(cubit.state.hasProfile, isTrue);
    expect(cubit.state.ownedTrades, {TradeTemplate.chimney});
    expect(cubit.state.steps, [
      OnboardingStep.profile,
      OnboardingStep.promo,
      OnboardingStep.callerCard,
      OnboardingStep.source,
    ]);
  });

  /// Loaded on a phone that reads [access].
  Future<void> onPhone([CallerCardAccess access = CallerCardAccess.off]) async {
    phone(access);
    await cubit.init();
  }

  test('S285: allowed, the role and then the contacts, saving in one span', () async {
    await onPhone();
    answers(CallerCardAccess.withoutContacts);
    phone(CallerCardAccess.on);
    final states = <OnboardingState>[];
    final subscription = cubit.stream.listen(states.add);
    addTearDown(subscription.cancel);

    await cubit.requestCallerCard();
    await flush();

    verifyInOrder([role.request, contacts.requestPermission, role.access]);
    expect(states.map((state) => (state.isSaving, state.callerCardAccess)), [
      (true, CallerCardAccess.off),
      (false, CallerCardAccess.on),
    ]);
    expect(cubit.state.callerCardRefused, isFalse);
  });

  test('S285: refused, the contacts are not asked for, and a refresh keeps it', () async {
    await onPhone();
    answers(CallerCardAccess.off);

    await cubit.requestCallerCard();

    expect(cubit.state.callerCardRefused, isTrue);
    expect(cubit.state.isSaving, isFalse);
    verifyNever(contacts.requestPermission);
    await cubit.refreshCallerCard();
    expect(cubit.state.callerCardRefused, isTrue);
  });

  test('S285: a refresh alone is never a refusal, and another access clears one', () async {
    await onPhone(CallerCardAccess.on);
    phone(CallerCardAccess.off);
    await cubit.refreshCallerCard();
    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
    expect(cubit.state.callerCardRefused, isFalse);

    answers(CallerCardAccess.off);
    await cubit.requestCallerCard();
    phone(CallerCardAccess.on);
    await cubit.refreshCallerCard();
    expect(cubit.state.callerCardAccess, CallerCardAccess.on);
    expect(cubit.state.callerCardRefused, isFalse);
  });

  test('S285: contacts refused', () async {
    await onPhone();
    answers(CallerCardAccess.withoutContacts);
    phone(CallerCardAccess.withoutContacts);
    when(contacts.requestPermission).thenAnswer((_) async => false);

    await cubit.requestCallerCard();

    expect(cubit.state.callerCardAccess, CallerCardAccess.withoutContacts);
    expect(cubit.state.callerCardRefused, isFalse);
  });

  test('S285: a second call, a refresh and next do nothing while a dialog is open', () async {
    await onPhone();
    final dialog = Completer<CallerCardAccess>();
    when(role.request).thenAnswer((_) => dialog.future);
    clearInteractions(role);

    final first = cubit.requestCallerCard();
    await cubit.requestCallerCard();
    await cubit.refreshCallerCard();
    cubit.next();
    expect(cubit.state.step, OnboardingStep.profile);
    dialog.complete(CallerCardAccess.off);
    await first;

    verify(role.request).called(1);
    verifyNever(role.access);
  });

  test('S285: a refresh that was reading when a dialog opened is dropped', () async {
    await onPhone();
    final read = Completer<CallerCardAccess>();
    when(role.access).thenAnswer((_) => read.future);
    final dialog = Completer<CallerCardAccess>();
    when(role.request).thenAnswer((_) => dialog.future);

    final refresh = cubit.refreshCallerCard();
    final request = cubit.requestCallerCard();
    read.complete(CallerCardAccess.on);
    await refresh;

    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
    dialog.complete(CallerCardAccess.off);
    await request;
  });

  test('S285: unsupported after loading keeps the step; after a request it is a refusal', () async {
    await onPhone();
    phone(CallerCardAccess.unsupported);
    await cubit.refreshCallerCard();
    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
    expect(cubit.state.callerCardRefused, isFalse);

    answers(CallerCardAccess.unsupported);
    await cubit.requestCallerCard();
    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
    expect(cubit.state.callerCardRefused, isTrue);
    expect(cubit.state.steps, contains(OnboardingStep.callerCard));
  });

  test('S285: an unsupported re-read after the contacts keeps the granted role', () async {
    await onPhone();
    answers(CallerCardAccess.withoutContacts);
    phone(CallerCardAccess.unsupported);

    await cubit.requestCallerCard();

    expect(cubit.state.callerCardAccess, CallerCardAccess.withoutContacts);
    expect(cubit.state.callerCardRefused, isFalse);
  });

  test('S285: a failing contacts request ends the saving and keeps the role', () async {
    await onPhone();
    answers(CallerCardAccess.withoutContacts);
    when(contacts.requestPermission).thenThrow(Exception('busy'));

    await cubit.requestCallerCard();
    await flush();

    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.callerCardAccess, CallerCardAccess.withoutContacts);
    expect(errors, hasLength(1));
  });

  for (final permission in ContactsPermission.values) {
    test('S383: asked again and ${permission.name}', () async {
      await onPhone(CallerCardAccess.withoutContacts);
      answers(CallerCardAccess.withoutContacts);
      when(contacts.requestPermissionAgain).thenAnswer((_) async => permission);
      when(contacts.openPermissionSettings).thenAnswer((_) async {});

      await cubit.requestCallerCard();

      verify(contacts.requestPermissionAgain).called(1);
      verifyNever(contacts.requestPermission);
      if (permission == ContactsPermission.blocked) {
        verify(contacts.openPermissionSettings).called(1);
      } else {
        verifyNever(contacts.openPermissionSettings);
      }
      expect(cubit.state.isSaving, isFalse);
      // Back from the settings, the resume reads what was allowed there.
      phone(CallerCardAccess.on);
      await cubit.refreshCallerCard();
      expect(cubit.state.callerCardAccess, CallerCardAccess.on);
    });
  }

  test('S383: asking for the card never opens the settings', () async {
    await onPhone();
    answers(CallerCardAccess.withoutContacts);
    phone(CallerCardAccess.withoutContacts);

    await cubit.requestCallerCard();

    verifyNever(contacts.requestPermissionAgain);
    verifyNever(contacts.openPermissionSettings);
  });

  test('S285: openCallerCardSettings opens them', () async {
    await cubit.openCallerCardSettings();

    verify(role.openSettings).called(1);
  });

  test('S285: a result after close() changes nothing and asks for nothing more', () async {
    await onPhone();
    final dialog = Completer<CallerCardAccess>();
    when(role.request).thenAnswer((_) => dialog.future);
    final request = cubit.requestCallerCard();

    await cubit.close();
    dialog.complete(CallerCardAccess.withoutContacts);
    await request;

    expect(cubit.state.callerCardAccess, CallerCardAccess.off);
    verifyNever(contacts.requestPermission);
  });

  void consentIs(AnalyticsConsent value) => when(() => consent.consent).thenReturn(value);

  Future<void> Function() stores({required bool granted}) =>
      () => consent.setGranted(granted: granted);

  for (final answer in AnalyticsConsent.values) {
    test('S342: ${answer.name}: only an unanswered account gets the question', () async {
      consentIs(answer);
      has(profile);
      phone(CallerCardAccess.off);

      await cubit.init();

      final asks = answer == AnalyticsConsent.undecided;
      expect(cubit.state.asksAnalytics, asks);
      expect(cubit.state.steps, [
        OnboardingStep.profile,
        OnboardingStep.promo,
        OnboardingStep.callerCard,
        if (asks) OnboardingStep.analytics,
        OnboardingStep.source,
      ]);
    });
  }

  test('S342: after a failed trades read the question is still there', () async {
    consentIs(AnalyticsConsent.undecided);
    when(
      catalogService.watchTrades,
    ).thenAnswer((_) => Stream.error(const ServiceTypeNotFoundException('x')));

    await cubit.init();

    expect(cubit.state.steps, [
      OnboardingStep.profile,
      OnboardingStep.analytics,
      OnboardingStep.source,
    ]);
  });

  /// On the question, reached by going through the profile step.
  Future<void> onQuestion() async {
    consentIs(AnalyticsConsent.undecided);
    owns([chimney]);
    await cubit.init();
    await cubit.submit();
    expect(cubit.state.step, OnboardingStep.analytics);
  }

  for (final granted in [true, false]) {
    test('S343: the answer $granted is stored once, then the source step opens', () async {
      await onQuestion();
      final steps = cubit.state.steps;

      await cubit.answerAnalytics(granted: granted);
      await flush();

      verify(stores(granted: granted)).called(1);
      verifyNever(stores(granted: !granted));
      expect(cubit.state.step, OnboardingStep.source);
      expect(cubit.state.isSaving, isFalse);
      expect(signals, isEmpty);
      // The consent has changed; the screen does not read it again.
      consentIs(granted ? AnalyticsConsent.granted : AnalyticsConsent.refused);
      cubit.back();
      expect(cubit.state.step, OnboardingStep.analytics);
      expect(cubit.state.steps, steps);
    });
  }

  test('S343: an answer on another step stores nothing', () async {
    consentIs(AnalyticsConsent.undecided);
    await cubit.init();

    await cubit.answerAnalytics(granted: true);

    verifyNever(() => consent.setGranted(granted: any(named: 'granted')));
    expect(cubit.state.step, OnboardingStep.profile);
  });

  test('S344: skip stores nothing, and after back a new answer is stored', () async {
    await onQuestion();

    cubit.next();
    await flush();
    expect(cubit.state.step, OnboardingStep.source);
    verifyNever(() => consent.setGranted(granted: any(named: 'granted')));

    cubit.back();
    expect(cubit.state.step, OnboardingStep.analytics);
    await cubit.answerAnalytics(granted: true);
    cubit.back();
    await cubit.answerAnalytics(granted: false);

    verifyInOrder([stores(granted: true), stores(granted: false)]);
    expect(cubit.state.step, OnboardingStep.source);
    expect(signals, isEmpty);
  });

  test('S345: a failed write goes to the error channel and can be tried again', () async {
    await onQuestion();
    when(stores(granted: true)).thenThrow(Exception('disk'));

    await cubit.answerAnalytics(granted: true);
    await flush();

    expect(errors, hasLength(1));
    expect(cubit.state.step, OnboardingStep.analytics);
    expect(cubit.state.isSaving, isFalse);

    when(stores(granted: true)).thenAnswer((_) async {});
    await cubit.answerAnalytics(granted: true);
    expect(cubit.state.step, OnboardingStep.source);
  });

  test('S345: while an answer is stored a second call, next and back do nothing', () async {
    await onQuestion();
    final write = Completer<void>();
    when(stores(granted: true)).thenAnswer((_) => write.future);

    final first = cubit.answerAnalytics(granted: true);
    expect(cubit.state.isSaving, isTrue);
    await cubit.answerAnalytics(granted: false);
    cubit
      ..next()
      ..back();
    expect(cubit.state.step, OnboardingStep.analytics);
    write.complete();
    await first;

    verifyNever(stores(granted: false));
    expect(cubit.state.step, OnboardingStep.source);
  });

  for (final fails in [false, true]) {
    test('S345: a result after close() emits nothing, failed: $fails', () async {
      await onQuestion();
      final write = Completer<void>();
      when(stores(granted: true)).thenAnswer((_) => write.future);
      final answer = cubit.answerAnalytics(granted: true);
      await cubit.close();
      final before = cubit.state;

      fails ? write.completeError(Exception('disk')) : write.complete();
      await answer;
      await flush();

      expect(cubit.state, before);
      expect(errors, isEmpty);
      expect(signals, isEmpty);
    });
  }

  /// On the question, reached by skipping the profile step of a new account.
  Future<void> skippedToQuestion() async {
    consentIs(AnalyticsConsent.undecided);
    var stored = const <Trade>[];
    when(catalogService.watchTrades).thenAnswer((_) => Stream.value(stored));
    when(catalogService.ensureDefaults).thenAnswer((_) async => stored = [chimney]);
    await cubit.init();
    await cubit.skip();
    await flush();
  }

  test('skip before loading ends does nothing', () async {
    consentIs(AnalyticsConsent.undecided);

    await cubit.skip();
    await flush();

    verifyNever(catalogService.ensureDefaults);
    verifyNever(() => consent.setGranted(granted: any(named: 'granted')));
    expect(signals, isEmpty);
    expect(cubit.state, const OnboardingState());
  });

  test('S379: skip on the profile step opens the question without finishing', () async {
    await skippedToQuestion();

    verify(catalogService.ensureDefaults).called(1);
    expect(cubit.state.step, OnboardingStep.analytics);
    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.ownedTrades, {TradeTemplate.chimney});
    expect(cubit.state.steps, [
      OnboardingStep.profile,
      OnboardingStep.analytics,
      OnboardingStep.source,
    ]);
    expect(signals, isEmpty);
  });

  for (final granted in [true, false]) {
    test('S379: the answer $granted after a skip is stored and finishes once', () async {
      await skippedToQuestion();

      await cubit.answerAnalytics(granted: granted);
      await cubit.answerAnalytics(granted: granted);
      cubit.next();
      await flush();

      verify(stores(granted: granted)).called(1);
      expect(signals, [OnboardingSignal.finished]);
      expect(cubit.state.step, OnboardingStep.analytics);
    });
  }

  test('S379: skip on the question after a skip finishes once and stores nothing', () async {
    await skippedToQuestion();

    cubit
      ..next()
      ..next();
    await flush();

    expect(signals, [OnboardingSignal.finished]);
    verifyNever(() => consent.setGranted(granted: any(named: 'granted')));
    verify(catalogService.ensureDefaults).called(1);
  });

  test('S379: a failed write after a skip does not finish, and the step stays', () async {
    await skippedToQuestion();
    when(stores(granted: true)).thenThrow(Exception('disk'));

    await cubit.answerAnalytics(granted: true);
    await flush();

    expect(errors, hasLength(1));
    expect(signals, isEmpty);
    expect(cubit.state.step, OnboardingStep.analytics);
    expect(cubit.state.isSaving, isFalse);
  });

  test('S379: back does nothing while the answer after a skip is stored', () async {
    await skippedToQuestion();
    final write = Completer<void>();
    when(stores(granted: true)).thenAnswer((_) => write.future);

    final answer = cubit.answerAnalytics(granted: true);
    cubit.back();
    expect(cubit.state.step, OnboardingStep.analytics);
    expect(cubit.state.askedAfterSkip, isTrue);
    write.complete();
    await answer;
    await flush();

    expect(signals, [OnboardingSignal.finished]);
  });

  test('S379: a failed trades read after storing still opens the question', () async {
    consentIs(AnalyticsConsent.undecided);
    await cubit.init();
    when(
      catalogService.watchTrades,
    ).thenAnswer((_) => Stream.error(const ServiceTypeNotFoundException('x')));

    await cubit.skip();
    await flush();

    expect(cubit.state.step, OnboardingStep.analytics);
    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.tradesFailed, isTrue);
    expect(cubit.state.ownedTrades, isEmpty);
    expect(errors, hasLength(1));
  });

  test('S380: without the question skip finishes at once', () async {
    consentIs(AnalyticsConsent.refused);
    await cubit.init();

    await cubit.skip();
    await flush();

    expect(signals, [OnboardingSignal.finished]);
    expect(cubit.state.step, OnboardingStep.profile);
  });

  test('S380: defaults that cannot be stored leave the profile step open', () async {
    consentIs(AnalyticsConsent.undecided);
    when(catalogService.ensureDefaults).thenThrow(const CatalogNotSyncedException());
    await cubit.init();

    await cubit.skip();
    await flush();

    expect(cubit.state.step, OnboardingStep.profile);
    expect(cubit.state.askedAfterSkip, isFalse);
    expect(cubit.state.isSaving, isFalse);
    expect(errors, hasLength(1));
    expect(signals, isEmpty);
  });

  test('S381: back after a skip returns to the profile and the steps run as usual', () async {
    // With steps between the two, one step back would not be the profile.
    has(profile);
    phone(CallerCardAccess.off);
    await skippedToQuestion();

    cubit.back();
    expect(cubit.state.step, OnboardingStep.profile);
    expect(cubit.state.askedAfterSkip, isFalse);
    await cubit.submit();
    expect(cubit.state.step, OnboardingStep.promo);
    cubit.next();
    expect(cubit.state.step, OnboardingStep.callerCard);
    cubit.next();
    expect(cubit.state.step, OnboardingStep.analytics);
    await cubit.answerAnalytics(granted: true);
    await flush();

    expect(cubit.state.step, OnboardingStep.source);
    expect(signals, isEmpty);
    verifyNever(() => catalogService.copyDefaults(any()));
  });
}
