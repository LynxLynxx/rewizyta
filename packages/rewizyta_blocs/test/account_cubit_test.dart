import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockSyncService() extends Mock implements SyncService;

class MockAuthService() extends Mock implements AuthService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

void main() {
  late MockSyncService syncService;
  late MockAuthService authService;
  late MockAnalyticsConsentService consentService;
  late StreamController<SyncStatus> statuses;
  late StreamController<AnalyticsConsent> consents;

  setUp(() {
    syncService = MockSyncService();
    authService = MockAuthService();
    consentService = MockAnalyticsConsentService();
    consents = StreamController<AnalyticsConsent>.broadcast();
    when(() => consentService.consent).thenReturn(AnalyticsConsent.unavailable);
    when(consentService.watch).thenAnswer((_) => consents.stream);
    when(() => consentService.setGranted(granted: any(named: 'granted'))).thenAnswer((_) async {});
    // Broadcast: a single-subscription controller's close() never completes
    // without a listener, which would hang tearDown.
    statuses = StreamController<SyncStatus>.broadcast();
    when(() => syncService.status).thenReturn(const SyncStatus(pendingCount: 2));
    when(syncService.watchStatus).thenAnswer((_) => statuses.stream);
    when(authService.signOut).thenAnswer((_) async {});
  });

  tearDown(() async {
    await statuses.close();
    await consents.close();
  });

  AccountCubit build() => AccountCubit(authService, syncService, consentService);

  test('starts from the outbox count the sync already knows', () {
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state, const AccountState(pendingCount: 2));
    expect(cubit.state.hasUnsent, isTrue);
  });

  test('follows the outbox while the screen is open', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);

    statuses.add(const SyncStatus());
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, const AccountState());
    expect(cubit.state.hasUnsent, isFalse);
  });

  test('signOut signs out through the auth service', () async {
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.signOut();

    verify(authService.signOut).called(1);
  });

  for (final consent in AnalyticsConsent.values) {
    test('S194: starts from and follows the consent $consent', () async {
      when(() => consentService.consent).thenReturn(consent);
      final cubit = build();
      addTearDown(cubit.close);
      expect(cubit.state.consent, consent);

      cubit.init();
      for (final next in AnalyticsConsent.values) {
        consents.add(next);
        await pumpEventQueue();
        expect(cubit.state.consent, next);
      }
    });
  }

  for (final granted in [true, false]) {
    test('S194: a tap to $granted goes to the service, and the state follows it', () async {
      final before = granted ? AnalyticsConsent.refused : AnalyticsConsent.granted;
      when(() => consentService.consent).thenReturn(before);
      final cubit = build()..init();
      addTearDown(cubit.close);

      await cubit.setAnalyticsGranted(granted: granted);

      verify(() => consentService.setGranted(granted: granted)).called(1);
      expect(cubit.state.consent, before);
      final after = granted ? AnalyticsConsent.granted : AnalyticsConsent.refused;
      consents.add(after);
      await pumpEventQueue();
      expect(cubit.state.consent, after);
    });
  }

  test('S194: a change of the pending count keeps the consent', () async {
    final cubit = build()..init();
    addTearDown(cubit.close);

    consents.add(AnalyticsConsent.granted);
    await pumpEventQueue();
    statuses.add(const SyncStatus(pendingCount: 5));
    await pumpEventQueue();

    expect(
      cubit.state,
      const AccountState(pendingCount: 5, consent: AnalyticsConsent.granted),
    );
  });

  test('S194: a failed write emits an error and keeps the consent', () async {
    when(() => consentService.consent).thenReturn(AnalyticsConsent.granted);
    when(
      () => consentService.setGranted(granted: false),
    ).thenAnswer((_) async => throw Exception('disk'));
    final cubit = build();
    addTearDown(cubit.close);
    final error = expectLater(cubit.errorStream, emits(isA<LocalizedException>()));

    await cubit.setAnalyticsGranted(granted: false);

    await error;
    expect(cubit.state.consent, AnalyticsConsent.granted);
  });

  test('a tap while the answer is being stored is dropped, the next one is not', () async {
    final write = Completer<void>();
    when(
      () => consentService.setGranted(granted: any(named: 'granted')),
    ).thenAnswer((_) => write.future);
    final cubit = build();
    addTearDown(cubit.close);

    final first = cubit.setAnalyticsGranted(granted: true);
    await cubit.setAnalyticsGranted(granted: false);
    write.complete();
    await first;
    await cubit.setAnalyticsGranted(granted: false);

    verify(() => consentService.setGranted(granted: true)).called(1);
    verify(() => consentService.setGranted(granted: false)).called(1);
  });

  test('a failed write does not block the next tap', () async {
    when(
      () => consentService.setGranted(granted: true),
    ).thenAnswer((_) async => throw Exception('disk'));
    final cubit = build();
    addTearDown(cubit.close);

    await cubit.setAnalyticsGranted(granted: true);
    await cubit.setAnalyticsGranted(granted: true);

    verify(() => consentService.setGranted(granted: true)).called(2);
  });
}
