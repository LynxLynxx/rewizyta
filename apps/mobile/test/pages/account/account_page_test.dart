import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/export_state_mixin.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta/pages/account/change_password_sheet.dart';
import 'package:rewizyta/pages/account/delete_account_sheet.dart';
import 'package:rewizyta/pages/account/widgets/account_email_card.dart';
import 'package:rewizyta/pages/account/widgets/analytics_switch.dart';
import 'package:rewizyta/pages/account/widgets/change_password_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../../helpers/fake_share.dart';
import '../../helpers/pump_app.dart';

class MockAccountCubit() extends MockCubit<AccountState> implements AccountCubit;

class MockAuthService() extends Mock implements AuthService;

class MockSyncService() extends Mock implements SyncService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockAccountService() extends Mock implements AccountService;

class MockDeleteAccountCubit() extends MockCubit<DeleteAccountState> implements DeleteAccountCubit;

class MockChangePasswordCubit()
    extends MockCubit<ChangePasswordState>
    implements ChangePasswordCubit;

class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

void main() {
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  const running = AccountState(exportStatus: AccountExportStatus.running);
  final share = FakeShare();
  late MockAccountCubit cubit;
  late Directory temporary;

  setUpAll(() => SharePlatform.instance = share);

  setUp(() {
    share.reset();
    temporary = Directory.systemTemp.createTempSync('account_page');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => temporary.path,
    );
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

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      null,
    );
    temporary.deleteSync(recursive: true);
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
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );

    expect(tester.widget<FilledButton>(exportButton()).onPressed, isNull);
    // Under the export and under the deletion.
    expect(find.text('Wymaga internetu.'), findsNWidgets(2));
  });

  Finder passwordButton() => find.widgetWithText(OutlinedButton, 'Zmień hasło');

  const signedIn = AccountState(email: 'dev@example.com', consent: AnalyticsConsent.granted);

  testWidgets('S365: the card with the address stands above the analytics switch', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(signedIn);

    await tester.pumpApp(subject());

    expect(find.text('E-mail'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('dev@example.com')).style!.fontFamily,
      AppFonts.mono,
    );
    expect(find.textContaining('Służy tylko do logowania.'), findsOneWidget);
    expect(
      tester.getBottomLeft(passwordButton()).dy,
      lessThan(tester.getTopLeft(find.byType(SwitchListTile)).dy),
    );
  });

  testWidgets('S365: no card without a session', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(find.byType(Card), findsNothing);
    expect(passwordButton(), findsNothing);
    expect(tester.getSize(find.byType(AccountEmailCard)).height, 0);
  });

  testWidgets('S365: a long address wraps at 200 % text size', (tester) async {
    final address = '${'very.long.address' * 4}@example.com';
    when(() => cubit.state).thenReturn(AccountState(email: address));
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpApp(subject());

    expect(tester.takeException(), isNull);
    expect(MediaQuery.textScalerOf(tester.element(find.byType(AccountView))).scale(10), 20);
    final size = tester.getSize(find.text(address));
    expect(size.width, lessThan(360));
    expect(size.height, greaterThan(100));
  });

  testWidgets('accountChangePassword has space above it', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState(email: 'jan@example.com'));

    await tester.pumpApp(subject());

    final hint = lookupAppLocalizations(const Locale('pl')).accountEmailHint;
    final gap =
        tester.getTopLeft(find.byType(ChangePasswordButton)).dy -
        tester.getBottomLeft(find.text(hint)).dy;
    expect(gap, greaterThanOrEqualTo(AppSpacing.sm));
  });

  testWidgets('a running export turns accountChangePassword off', (tester) async {
    when(() => cubit.state).thenReturn(
      const AccountState(email: 'dev@example.com', exportStatus: AccountExportStatus.running),
    );

    await tester.pumpApp(subject());

    expect(tester.widget<OutlinedButton>(passwordButton()).onPressed, isNull);
  });

  testWidgets('accountChangePassword opens the sheet, offline too', (tester) async {
    final change = MockChangePasswordCubit();
    when(() => change.state).thenReturn(const ChangePasswordState());
    final dependencies = _TestDependencies()..factory<ChangePasswordCubit>(() => change);
    addTearDown(() => dependencies.reset);
    when(() => cubit.state).thenReturn(signedIn);

    await tester.pumpApp(
      subject(),
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );
    await tester.tap(passwordButton());
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordSheetView), findsOneWidget);
  });

  Finder deleteButton() => find.widgetWithText(TextButton, 'Usuń konto');

  testWidgets('accountDelete is the last item, below sign out, in the error colour', (
    tester,
  ) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(subject());

    expect(
      tester.getBottomLeft(find.byType(OutlinedButton)).dy,
      lessThan(tester.getTopLeft(deleteButton()).dy),
    );
    final button = tester.widget<TextButton>(deleteButton());
    expect(button.onPressed, isNotNull);
    expect(
      button.style!.foregroundColor!.resolve({}),
      Theme.of(tester.element(deleteButton())).colorScheme.error,
    );
  });

  testWidgets('S326: offline accountDelete is disabled and says why', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());

    await tester.pumpApp(
      subject(),
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );

    expect(tester.widget<TextButton>(deleteButton()).onPressed, isNull);
    expect(
      find.descendant(
        of: find.ancestor(of: deleteButton(), matching: find.byType(NeedsInternet)),
        matching: find.text('Wymaga internetu.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('S326: accountDelete is disabled while an export runs', (tester) async {
    when(() => cubit.state).thenReturn(running);

    await tester.pumpApp(subject());

    expect(tester.widget<TextButton>(deleteButton()).onPressed, isNull);
  });

  for (final (answer, exports) in [('Anuluj', 0), ('Eksportuj dane', 1)]) {
    testWidgets('S328: $answer in the deletion sheet closes it, then $exports export', (
      tester,
    ) async {
      final deletion = MockDeleteAccountCubit();
      when(() => deletion.state).thenReturn(const DeleteAccountState());
      _TestDependencies().factory<DeleteAccountCubit>(() => deletion);
      addTearDown(() => Dependencies.instance.reset);
      when(() => cubit.state).thenReturn(const AccountState());
      // Tall enough for the whole sheet.
      tester.view
        ..physicalSize = const Size(800, 1200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpApp(subject());
      await tester.tap(deleteButton());
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(DeleteAccountSheet),
          matching: find.widgetWithText(TextButton, answer),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DeleteAccountSheet), findsNothing);
      if (exports == 0) {
        verifyNever(() => cubit.exportData(share: any(named: 'share')));
      } else {
        verify(() => cubit.exportData(share: any(named: 'share'))).called(1);
      }
    });
  }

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

  /// Lets real file and channel work finish, which fake async never does.
  Future<void> settleIo(WidgetTester tester, bool Function() isDone) async {
    for (var i = 0; i < 100 && !isDone(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  File previousExport() =>
      File('${temporary.path}/export/rewizyta-2020-01-01.zip')..createSync(recursive: true);

  /// Whether `shareExport` left nothing shared and no file behind.
  void expectNothingShared() {
    expect(share.shared, isEmpty);
    expect(Directory('${temporary.path}/export').existsSync(), isFalse);
  }

  testWidgets('a tap removes the previous ZIP even if the fetch then fails', (tester) async {
    when(() => cubit.state).thenReturn(const AccountState());
    final old = previousExport();

    await tester.pumpApp(subject());
    // The mock never calls share, as when the fetch fails.
    await tester.tap(exportButton());
    await settleIo(tester, () => !old.existsSync());

    expect(old.existsSync(), isFalse);
  });

  group('leaving while the export runs', () {
    late ValueNotifier<bool> isShown;
    late StreamController<Object> errors;
    late StreamController<AccountExportHasUnsent> unsent;

    setUp(() {
      isShown = ValueNotifier(true);
      errors = StreamController<Object>.broadcast();
      unsent = signals();
      when(() => cubit.errorStream).thenAnswer((_) => errors.stream);
      when(() => cubit.state).thenReturn(const AccountState());
    });

    tearDown(() async {
      isShown.dispose();
      await errors.close();
    });

    /// Pushes the screen, taps the export and returns what the cubit was given
    /// to share the ZIP with.
    Future<Future<void> Function(Uint8List)> startExport(WidgetTester tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                // The switch of a tab, as the shell does it.
                builder: (context) => ValueListenableBuilder(
                  valueListenable: isShown,
                  builder: (context, enabled, child) => TickerMode(enabled: enabled, child: child!),
                  child: subject(),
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
      return verify(() => cubit.exportData(share: captureAny(named: 'share'))).captured.single
          as Future<void> Function(Uint8List);
    }

    NavigatorState navigator(WidgetTester tester) =>
        tester.state<NavigatorState>(find.byType(Navigator));

    Future<void> expectDropped(
      WidgetTester tester,
      Future<void> Function(Uint8List) hand,
    ) async {
      await tester.runAsync(() => hand(Uint8List(1)));
      errors.add(const LocalizedAccountFailedException(AccountFailure.offline));
      unsent.add(const AccountExportHasUnsent(count: 1));
      await tester.pumpAndSettle();

      expectNothingShared();
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    }

    testWidgets('a screen that stays shares the ZIP', (tester) async {
      final hand = await startExport(tester);

      await tester.runAsync(() => hand(Uint8List(1)));

      expect(share.shared.single.files!.single.path, contains('/export/rewizyta-2'));
    });

    testWidgets("S435: one client's export is shared as rewizyta-klient", (tester) async {
      when(
        () => cubit.exportData(
          clientId: 'c1',
          share: any(named: 'share'),
          ignoreUnsent: any(named: 'ignoreUnsent'),
        ),
      ).thenAnswer((_) async {});
      await tester.pumpApp(subject());
      // As the client card does, through the same mixin.
      final state = tester.state(find.byType(AccountView)) as ExportStateMixin<AccountView>;
      unawaited(state.startExport(clientId: 'c1'));
      final hand =
          verify(
                () => cubit.exportData(
                  clientId: 'c1',
                  share: captureAny(named: 'share'),
                ),
              ).captured.single
              as Future<void> Function(Uint8List);

      await tester.runAsync(() => hand(Uint8List(1)));

      expect(share.shared.single.files!.single.path, contains('/export/rewizyta-klient-2'));
    });

    void setLifecycle(WidgetTester tester, List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);

    const toBackground = [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ];
    const toForeground = [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ];

    testWidgets('a result in the background is shared once, after the return', (tester) async {
      final hand = await startExport(tester);

      setLifecycle(tester, toBackground);
      var isDone = false;
      unawaited(hand(Uint8List(1)).whenComplete(() => isDone = true));
      await settleIo(tester, () => share.shared.isNotEmpty);

      expectNothingShared();

      setLifecycle(tester, toForeground);
      await settleIo(tester, () => isDone);
      setLifecycle(tester, toBackground);
      setLifecycle(tester, toForeground);
      await tester.pump();

      expect(share.shared, hasLength(1));
    });

    testWidgets('a result in the background of a screen then left is dropped', (tester) async {
      final hand = await startExport(tester);

      setLifecycle(tester, toBackground);
      var isDone = false;
      unawaited(hand(Uint8List(1)).whenComplete(() => isDone = true));
      // Frames are off while paused, so only an inactive app can take the page down.
      setLifecycle(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive]);
      navigator(tester).pop();
      await tester.pumpAndSettle();
      await settleIo(tester, () => isDone);

      // The disposed screen ends the wait itself, still in the background.
      expect(isDone, isTrue);
      expectNothingShared();

      setLifecycle(tester, [AppLifecycleState.resumed]);
      await tester.pump();

      expectNothingShared();
    });

    testWidgets('by going back shares nothing', (tester) async {
      final hand = await startExport(tester);

      navigator(tester).pop();
      await tester.pumpAndSettle();
      await tester.runAsync(() => hand(Uint8List(1)));

      expectNothingShared();
    });

    testWidgets('a result right after a push, before any frame, is dropped', (tester) async {
      final hand = await startExport(tester);

      navigator(tester).push(MaterialPageRoute<void>(builder: (context) => const Scaffold()));
      await tester.runAsync(() => hand(Uint8List(1)));

      expectNothingShared();
    });

    testWidgets('for another tab drops it, also once back', (tester) async {
      final hand = await startExport(tester);

      isShown.value = false;
      await tester.pump();
      isShown.value = true;
      await tester.pump();

      await expectDropped(tester, hand);

      // Errors of the analytics switch still show.
      errors.add(LocalizedException.create(Exception('disk')));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('for another page drops it, also once back', (tester) async {
      final hand = await startExport(tester);

      navigator(tester).push(MaterialPageRoute<void>(builder: (context) => const Scaffold()));
      await tester.pumpAndSettle();
      navigator(tester).pop();
      await tester.pumpAndSettle();

      await expectDropped(tester, hand);
    });

    testWidgets('for a page closed again before it covered the screen drops it', (tester) async {
      final hand = await startExport(tester);

      // Tickers stay on until the new page is fully in, so only the route tells.
      navigator(tester).push(MaterialPageRoute<void>(builder: (context) => const Scaffold()));
      await tester.pump();
      navigator(tester).pop();
      await tester.pumpAndSettle();

      await expectDropped(tester, hand);
    });

    testWidgets('leaves the button working, and the next export shares', (tester) async {
      final sync = MockSyncService();
      final consent = MockAnalyticsConsentService();
      final accountService = MockAccountService();
      final fetch = Completer<Uint8List>();
      when(() => sync.status).thenReturn(const SyncStatus());
      when(sync.watchStatus).thenAnswer((_) => const Stream.empty());
      when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
      when(consent.watch).thenAnswer((_) => const Stream.empty());
      when(accountService.fetchExport).thenAnswer((_) => fetch.future);
      final real = AccountCubit(MockAuthService(), sync, consent, accountService);
      addTearDown(real.close);
      bool isEnabled() => tester.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

      await tester.pumpApp(
        ValueListenableBuilder(
          valueListenable: isShown,
          builder: (context, enabled, child) => TickerMode(enabled: enabled, child: child!),
          child: BlocProvider<AccountCubit>.value(value: real, child: const AccountView()),
        ),
      );
      await tester.tap(exportButton());
      await tester.pump();
      isShown.value = false;
      await tester.pump();
      isShown.value = true;
      await tester.pump();
      fetch.complete(Uint8List(1));
      await settleIo(tester, isEnabled);

      expect(isEnabled(), isTrue);
      expect(share.shared, isEmpty);

      await tester.tap(exportButton());
      await settleIo(tester, () => share.shared.isNotEmpty && isEnabled());

      expect(share.shared, hasLength(1));
    });
  });
}
