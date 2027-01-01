import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

class MockSyncService() extends Mock implements SyncService;

class MockAuthService() extends Mock implements AuthService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockAccountService() extends Mock implements AccountService;

void main() {
  late MockSyncService syncService;
  late MockAuthService authService;
  late MockAnalyticsConsentService consentService;
  late MockAccountService accountService;
  late StreamController<SyncStatus> statuses;
  late StreamController<AnalyticsConsent> consents;

  setUp(() {
    syncService = MockSyncService();
    authService = MockAuthService();
    consentService = MockAnalyticsConsentService();
    accountService = MockAccountService();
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

  AccountCubit build() => AccountCubit(authService, syncService, consentService, accountService);

  test('starts from the outbox count the sync already knows', () {
    final cubit = build();
    addTearDown(cubit.close);

    expect(cubit.state, const AccountState(pendingCount: 2));
    expect(cubit.state.hasUnsent, isTrue);
  });

  test(
    'S365: holds the address of the session, keeps it on updates, hides it in toString',
    () async {
      when(() => authService.email).thenReturn('dev@example.com');
      final cubit = build()..init();
      addTearDown(cubit.close);

      statuses.add(const SyncStatus());
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.email, 'dev@example.com');
      expect(cubit.state.pendingCount, 0);
      expect(cubit.state.toString(), isNot(contains('dev@example.com')));
    },
  );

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

  group('S94: export', () {
    final zip = Uint8List.fromList([80, 75]);
    late List<Uint8List> shared;
    late Completer<Uint8List> fetch;

    Future<void> share(Uint8List bytes) async => shared.add(bytes);

    setUp(() {
      shared = [];
      fetch = Completer<Uint8List>();
      when(
        () => accountService.fetchExport(ignoreUnsent: any(named: 'ignoreUnsent')),
      ).thenAnswer((_) => fetch.future);
    });

    test('runs until the share sheet returns, and hands it the ZIP', () async {
      final cubit = build();
      addTearDown(cubit.close);
      final sheet = Completer<void>();

      final export = cubit.exportData(
        share: (bytes) {
          shared.add(bytes);
          return sheet.future;
        },
      );
      expect(cubit.state.isExporting, isTrue);
      fetch.complete(zip);
      await pumpEventQueue();
      expect(cubit.state.isExporting, isTrue);
      sheet.complete();
      await export;

      expect(cubit.state.isExporting, isFalse);
      expect(shared, [zip]);
    });

    for (final (clientId, ignoreUnsent) in [(null, false), ('c1', false), ('c1', true)]) {
      test('S291: passes the client id $clientId, ignoring unsent: $ignoreUnsent', () async {
        when(
          () => accountService.fetchExport(clientId: clientId, ignoreUnsent: ignoreUnsent),
        ).thenAnswer((_) async => zip);
        final cubit = build();
        addTearDown(cubit.close);

        await cubit.exportData(share: share, clientId: clientId, ignoreUnsent: ignoreUnsent);

        verify(
          () => accountService.fetchExport(clientId: clientId, ignoreUnsent: ignoreUnsent),
        ).called(1);
        expect(shared, [zip]);
      });
    }

    test('a second call while running starts nothing', () async {
      final cubit = build();
      addTearDown(cubit.close);

      final export = cubit.exportData(share: share);
      await cubit.exportData(share: share);
      fetch.complete(zip);
      await export;

      verify(() => accountService.fetchExport()).called(1);
      expect(shared, hasLength(1));
    });

    test('progress survives a change of the pending count and the consent', () async {
      final cubit = build()..init();
      addTearDown(cubit.close);

      unawaited(cubit.exportData(share: share));
      statuses.add(const SyncStatus(pendingCount: 7));
      consents.add(AnalyticsConsent.granted);
      await pumpEventQueue();

      expect(cubit.state.isExporting, isTrue);
    });

    test('unsent changes raise the dialog signal, and ignoring them exports', () async {
      when(
        () => accountService.fetchExport(),
      ).thenAnswer((_) async => throw const UnsentChangesException(3));
      final cubit = build();
      addTearDown(cubit.close);
      final signal = expectLater(cubit.signalStream, emits(const AccountExportHasUnsent(count: 3)));

      await cubit.exportData(share: share);
      await signal;
      expect(cubit.state.isExporting, isFalse);
      expect(shared, isEmpty);

      fetch.complete(zip);
      await cubit.exportData(share: share, ignoreUnsent: true);

      verify(() => accountService.fetchExport(ignoreUnsent: true)).called(1);
      expect(shared, [zip]);
    });

    for (final failure in AccountFailure.values) {
      test('$failure is emitted as an error, and the export can be repeated', () async {
        when(
          () => accountService.fetchExport(),
        ).thenAnswer((_) async => throw AccountFailedException(failure));
        final cubit = build();
        addTearDown(cubit.close);
        final error = expectLater(
          cubit.errorStream,
          emits(LocalizedAccountFailedException(failure)),
        );

        await cubit.exportData(share: share);

        await error;
        expect(cubit.state.isExporting, isFalse);
        expect(shared, isEmpty);
      });
    }

    test('a share sheet that cannot open is reported like a server error', () async {
      final cubit = build();
      addTearDown(cubit.close);
      final error = expectLater(
        cubit.errorStream,
        emits(const LocalizedAccountFailedException(AccountFailure.server)),
      );
      fetch.complete(zip);

      await cubit.exportData(share: (_) async => throw Exception('no activity'));

      await error;
      expect(cubit.state.isExporting, isFalse);
    });

    test('a result that arrives after close is dropped', () async {
      final cubit = build();
      final export = cubit.exportData(share: share);

      await cubit.close();
      fetch.complete(zip);
      await export;

      expect(shared, isEmpty);
    });

    for (final error in <Exception>[
      const UnsentChangesException(1),
      const AccountFailedException(AccountFailure.offline),
    ]) {
      test('$error after close is silent', () async {
        final cubit = build();
        final export = cubit.exportData(share: share);

        await cubit.close();
        fetch.completeError(error);

        await expectLater(export, completes);
      });
    }
  });
}
