import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta/pages/account/widgets/analytics_switch.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../../helpers/fake_share.dart';
import '../../helpers/pump_app.dart';

class MockAccountCubit() extends MockCubit<AccountState> implements AccountCubit;

class MockAuthService() extends Mock implements AuthService;

class MockSyncService() extends Mock implements SyncService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockAccountService() extends Mock implements AccountService;

void main() {
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const running = AccountState(exportStatus: AccountExportStatus.running);
  final share = FakeShare();
  late MockAccountCubit cubit;

  setUpAll(() => SharePlatform.instance = share);

  setUp(() {
    share.reset();
    cubit = MockAccountCubit();
    when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
    when(
      () => cubit.exportData(
        share: any(named: 'share'),
        ignoreUnsent: any(named: 'ignoreUnsent'),
      ),
    ).thenAnswer((_) async {});
    when(() => cubit.signOut()).thenAnswer((_) async {});
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(
      () => cubit.setAnalyticsGranted(granted: any(named: 'granted')),
    ).thenAnswer((_) async {});
  });

  Widget subject() => BlocProvider<AccountCubit>.value(value: cubit, child: const AccountView());

  testWidgets('says what signing out keeps', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(find.text('Konto'), findsOneWidget);
    expect(find.textContaining('Klienci, terminy i historia zostają na koncie'), findsOneWidget);
  });

  testWidgets('signs out at once when nothing is unsent', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pump();

    verify(() => cubit.signOut()).called(1);
    expect(find.text('Wylogować się?'), findsNothing);
  });

  testWidgets('asks first when changes are unsent, and counts them', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 3));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();

    expect(find.text('Wylogować się?'), findsOneWidget);
    expect(find.textContaining('3 zmiany czekają na wysłanie.'), findsOneWidget);
    verifyNever(() => cubit.signOut());
  });

  testWidgets('Anuluj keeps the user signed in', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 1));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anuluj'));
    await tester.pumpAndSettle();

    verifyNever(() => cubit.signOut());
    expect(find.text('Wylogować się?'), findsNothing);
  });

  testWidgets('Wyloguj mimo to signs out', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(pendingCount: 1));

    await tester.pumpApp(subject());
    await tester.tap(find.text('Wyloguj się'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wyloguj mimo to'));
    await tester.pumpAndSettle();

    verify(() => cubit.signOut()).called(1);
  });

  for (final (consent, on) in [
    (AnalyticsConsent.granted, true),
    (AnalyticsConsent.refused, false),
    (AnalyticsConsent.undecided, false),
  ]) {
    testWidgets('S195: with $consent the switch is ${on ? 'on' : 'off'}; a tap calls the cubit', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(AccountState(consent: consent));

      await tester.pumpApp(subject());

      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, on);
      expect(find.text('Statystyki użycia'), findsOneWidget);
      expect(
        find.text(
          'Pomagają nam ulepszać aplikację. Bez danych Twoich klientów. '
          'Możesz to zmienić w każdej chwili.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(find.byType(SwitchListTile)).dy,
        lessThan(tester.getTopLeft(find.byType(OutlinedButton)).dy),
      );

      await tester.tap(find.byType(Switch));
      await tester.pump();

      verify(() => cubit.setAnalyticsGranted(granted: !on)).called(1);
      // The switch follows the state, not the tap.
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, on);
    });
  }

  testWidgets('S195: unavailable leaves no switch, no hint and no gap', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Statystyki użycia'), findsNothing);
    expect(find.textContaining('Pomagają nam'), findsNothing);
    expect(tester.getSize(find.byType(AnalyticsSwitch)).height, 0);
    expect(find.text('Wyloguj się'), findsOneWidget);
  });

  testWidgets('S196: a failed write shows a snackbar and the switch stays', (tester) async {
    final errors = StreamController<Object>.broadcast();
    addTearDown(errors.close);
    when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
    when(
      () => cubit.state,
    ).thenReturn(const AccountState(consent: AnalyticsConsent.granted));
    when(() => cubit.setAnalyticsGranted(granted: false)).thenAnswer((_) async {
      // What a failed database write turns into.
      errors.add(LocalizedException.create(Exception('disk')));
    });

    await tester.pumpApp(subject());
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(SnackBar, 'Coś poszło nie tak'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
  });

  /// The dialog signal, sent when the returned controller gets it.
  StreamController<AccountExportHasUnsent> signals() {
    final controller = StreamController<AccountExportHasUnsent>.broadcast();
    addTearDown(controller.close);
    when(() => cubit.signalStream).thenAnswer((_) => controller.stream);
    return controller;
  }

  Finder exportButton() => find.widgetWithText(FilledButton, 'Eksportuj dane');

  testWidgets('S95: the export button and what the file holds stand above sign out', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());
    final lead = find.text(
      'Dostaniesz plik ZIP z danymi konta: klientami, urządzeniami, wizytami i SMS-ami.',
    );

    expect(
      tester.getBottomLeft(exportButton()).dy,
      lessThan(tester.getTopLeft(lead).dy),
    );
    expect(
      tester.getBottomLeft(lead).dy,
      lessThan(tester.getTopLeft(find.byType(OutlinedButton)).dy),
    );

    await tester.tap(exportButton());

    verify(() => cubit.exportData(share: any(named: 'share'))).called(1);
  });

  testWidgets('S95: a running export disables the button and names its progress', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    when(() => cubit.state).thenReturn(running);

    await tester.pumpApp(subject());

    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Eksportuj dane'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('offline the export is disabled and says why', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(
      subject(),
      connection: connectionCubit(const AppConnectionState(isOffline: true)),
    );

    expect(tester.widget<FilledButton>(exportButton()).onPressed, isNull);
    expect(find.text('Wymaga internetu.'), findsOneWidget);
  });

  for (final (answer, exports) in [('Anuluj', 0), ('Eksportuj mimo to', 1)]) {
    testWidgets('S95: the unsent dialog counts the changes; $answer', (tester) async {
      when(() => cubit.state).thenReturn(const AccountState());
      final controller = signals();

      await tester.pumpApp(subject());
      controller.add(const AccountExportHasUnsent(count: 3));
      await tester.pumpAndSettle();

      expect(find.text('Eksportować bez ostatnich zmian?'), findsOneWidget);
      expect(find.text('3 zmiany czekają na wysłanie. Nie będzie ich w pliku.'), findsOneWidget);

      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      if (exports == 0) {
        verifyNever(
          () => cubit.exportData(
            share: any(named: 'share'),
            ignoreUnsent: any(named: 'ignoreUnsent'),
          ),
        );
      } else {
        verify(() => cubit.exportData(share: any(named: 'share'), ignoreUnsent: true)).called(1);
      }
    });
  }

  testWidgets('no dialog and no share sheet once the screen is behind another tab', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const AccountState());
    final controller = signals();
    final isShown = ValueNotifier(true);
    addTearDown(isShown.dispose);

    await tester.pumpApp(
      ValueListenableBuilder(
        valueListenable: isShown,
        builder: (context, enabled, child) => TickerMode(enabled: enabled, child: child!),
        child: subject(),
      ),
    );
    await tester.tap(exportButton());
    final hand =
        verify(() => cubit.exportData(share: captureAny(named: 'share'))).captured.single
            as Future<void> Function(Uint8List);
    isShown.value = false;
    await tester.pump();

    controller.add(const AccountExportHasUnsent(count: 1));
    await tester.pumpAndSettle();
    await tester.runAsync(() => hand(Uint8List(1)));

    expect(find.byType(AlertDialog), findsNothing);
    expect(share.shared, isEmpty);
  });

  for (final (failure, text) in [
    (AccountFailure.offline, 'Wymaga internetu.'),
    (AccountFailure.unauthorized, 'Sesja wygasła. Zaloguj się ponownie.'),
    (AccountFailure.reauthenticationRequired, 'Sesja wygasła. Zaloguj się ponownie.'),
    (AccountFailure.notFound, 'Nie znaleziono klienta.'),
    (AccountFailure.server, 'Nie udało się. Spróbuj za chwilę.'),
  ]) {
    testWidgets('S95: $failure shows its snackbar and the button works', (tester) async {
      final errors = StreamController<Object>.broadcast();
      addTearDown(errors.close);
      when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
      when(() => cubit.state).thenReturn(const AccountState());

      await tester.pumpApp(subject());
      errors.add(LocalizedException.create(AccountFailedException(failure)));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(SnackBar, text), findsOneWidget);
      expect(tester.widget<FilledButton>(exportButton()).onPressed, isNotNull);
    });
  }

  group('leaving while the export runs', () {
    late MockAccountService accountService;
    late Completer<Uint8List> fetch;
    late Directory temporary;

    AccountCubit realCubit() {
      final sync = MockSyncService();
      final consent = MockAnalyticsConsentService();
      when(() => sync.status).thenReturn(const SyncStatus());
      when(sync.watchStatus).thenAnswer((_) => const Stream.empty());
      when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
      when(consent.watch).thenAnswer((_) => const Stream.empty());
      return AccountCubit(MockAuthService(), sync, consent, accountService);
    }

    setUp(() {
      accountService = MockAccountService();
      fetch = Completer<Uint8List>();
      when(() => accountService.fetchExport()).thenAnswer((_) => fetch.future);
      temporary = Directory.systemTemp.createTempSync('account_page');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        (_) async => temporary.path,
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        pathProvider,
        null,
      );
      temporary.deleteSync(recursive: true);
    });

    testWidgets('by going back shares nothing', (tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => BlocProvider<AccountCubit>(
                  create: (context) => realCubit(),
                  child: const AccountView(),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(exportButton());
      await tester.pump();

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      fetch.complete(Uint8List(1));
      await tester.pumpAndSettle();

      verify(() => accountService.fetchExport()).called(1);
      expect(share.shared, isEmpty);
      expect(temporary.listSync(), isEmpty);
    });
  });
}
