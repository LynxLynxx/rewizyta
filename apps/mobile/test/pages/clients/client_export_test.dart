import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/common/export_button.dart';
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta/pages/clients/client_detail_page.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../../helpers/fake_share.dart';
import '../../helpers/pump_app.dart';

class MockClientDetailCubit() extends MockCubit<ClientDetailState> implements ClientDetailCubit;

class MockAuthService() extends Mock implements AuthService;

class MockSyncService() extends Mock implements SyncService;

class MockAnalyticsConsentService() extends Mock implements AnalyticsConsentService;

class MockAccountService() extends Mock implements AccountService;

const _client = ClientDetailState(
  client: ClientDetailViewModel(
    id: 'c1',
    name: 'Jan',
    phone: null,
    phoneLabel: null,
    addressLabel: null,
    note: null,
  ),
);

/// The export on the client card, over a real [AccountCubit].
void main() {
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final share = FakeShare();
  late MockClientDetailCubit cubit;
  late MockAccountService service;
  late AccountCubit account;
  late Directory temporary;

  setUpAll(() => SharePlatform.instance = share);

  setUp(() {
    share.reset();
    temporary = Directory.systemTemp.createTempSync('client_export');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => temporary.path,
    );
    cubit = MockClientDetailCubit();
    when(() => cubit.state).thenReturn(_client);
    when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
    service = MockAccountService();
    final sync = MockSyncService();
    when(() => sync.status).thenReturn(const SyncStatus());
    final consent = MockAnalyticsConsentService();
    when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
    account = AccountCubit(MockAuthService(), sync, consent, service);
  });

  tearDown(() async {
    await account.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      pathProvider,
      null,
    );
    temporary.deleteSync(recursive: true);
  });

  Widget subject() => MultiBlocProvider(
    providers: [
      BlocProvider<ClientDetailCubit>.value(value: cubit),
      BlocProvider<AccountCubit>.value(value: account),
    ],
    child: const ClientDetailView(),
  );

  Finder button() =>
      find.descendant(of: find.byType(ExportButton), matching: find.bySubtype<ButtonStyleButton>());

  bool isEnabled(WidgetTester tester) =>
      tester.widget<ButtonStyleButton>(button()).onPressed != null;

  Future<void> tapExport(WidgetTester tester) async {
    await tester.ensureVisible(button());
    await tester.tap(button());
    await tester.pump();
  }

  /// Lets real file and channel work finish, which fake async never does.
  Future<void> settleIo(WidgetTester tester, bool Function() isDone) async {
    for (var i = 0; i < 100 && !isDone(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  Future<Uint8List> fetch({bool ignoreUnsent = false}) =>
      service.fetchExport(clientId: 'c1', ignoreUnsent: ignoreUnsent);

  testWidgets('S292: a tap exports this client and shows progress', (tester) async {
    final handle = tester.ensureSemantics();
    final zip = Completer<Uint8List>();
    when(fetch).thenAnswer((_) => zip.future);

    await tester.pumpApp(subject());
    await tester.ensureVisible(find.text('Usuń klienta'));
    // Outlined here, so it does not compete with saving a visit.
    expect(tester.widget(button()), isA<OutlinedButton>());
    await tester.pump();
    final lead = find.text(
      'Dostaniesz plik ZIP z danymi tego klienta: urządzeniami, wizytami i SMS-ami.',
    );
    expect(tester.getBottomLeft(button()).dy, lessThan(tester.getTopLeft(lead).dy));
    expect(
      tester.getBottomLeft(lead).dy,
      lessThan(tester.getTopLeft(find.text('Usuń klienta')).dy),
    );
    await tapExport(tester);

    verify(fetch).called(1);
    expect(isEnabled(tester), isFalse);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Eksportuj dane klienta'), findsOneWidget);

    zip.complete(Uint8List(1));
    await settleIo(tester, () => share.shared.isNotEmpty && isEnabled(tester));

    expect(share.shared, hasLength(1));
    expect(isEnabled(tester), isTrue);
    handle.dispose();
  });

  testWidgets('S292: offline the export is disabled and says why', (tester) async {
    await tester.pumpApp(
      subject(),
      connection: connectionCubit(const AppConnectionState(banner: ConnectionBanner.offline)),
    );
    await tester.ensureVisible(button());

    expect(isEnabled(tester), isFalse);
    expect(find.text('Wymaga internetu.'), findsOneWidget);
  });

  for (final (answer, exports) in [('Anuluj', 0), ('Eksportuj mimo to', 1)]) {
    testWidgets('S293: unsent changes ask first; $answer', (tester) async {
      when(fetch).thenAnswer((_) async => throw const UnsentChangesException(2));
      when(() => fetch(ignoreUnsent: true)).thenAnswer((_) async => Uint8List(1));

      await tester.pumpApp(subject());
      await tapExport(tester);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);
      verifyNever(() => fetch(ignoreUnsent: true));

      await tester.tap(find.text(answer));
      // Not pumpAndSettle: the spinner of the second try never settles.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await settleIo(tester, () => share.shared.length == exports && isEnabled(tester));

      expect(find.byType(AppDialog), findsNothing);
      expect(share.shared, hasLength(exports));
      // The first try, and with "anyway" one more for the same client.
      verify(fetch).called(1);
      if (exports == 0) {
        verifyNever(() => fetch(ignoreUnsent: true));
      } else {
        verify(() => fetch(ignoreUnsent: true)).called(1);
      }
    });
  }

  testWidgets('S294: a client the server lacks says so once; the button works again', (
    tester,
  ) async {
    when(fetch)
        .thenAnswer((_) async => throw const AccountFailedException(AccountFailure.notFound));

    await tester.pumpApp(subject());
    await tapExport(tester);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(SnackBar, 'Nie znaleziono klienta.'), findsOneWidget);
    // A second one would be queued behind the first.
    ScaffoldMessenger.of(tester.element(find.byType(ClientDetailView))).removeCurrentSnackBar();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    await tapExport(tester);

    verify(fetch).called(2);
  });

  for (final (name, open) in <(String, void Function(BuildContext))>[
    (
      'page',
      (context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (context) => const Scaffold()),
      ),
    ),
    (
      'sheet',
      (context) => showModalBottomSheet<void>(
        context: context,
        builder: (context) => const SizedBox(),
      ),
    ),
  ]) {
    testWidgets('S295: with a $name on top when the export ends, nothing is shared', (
      tester,
    ) async {
      final zip = Completer<Uint8List>();
      when(fetch).thenAnswer((_) => zip.future);

      await tester.pumpApp(subject());
      await tapExport(tester);
      open(tester.element(find.byType(ClientDetailView)));
      // Not pumpAndSettle: the spinner under a sheet never settles.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      zip.complete(Uint8List(1));
      await settleIo(tester, () => !account.state.isExporting);

      expect(account.state.isExporting, isFalse);
      expect(share.shared, isEmpty);
      expect(Directory('${temporary.path}/export').existsSync(), isFalse);
    });
  }

  testWidgets('a dropped account export leaves the client ZIP shared after it', (tester) async {
    final whole = Completer<Uint8List>();
    when(service.fetchExport).thenAnswer((_) => whole.future);
    when(fetch).thenAnswer((_) async => Uint8List(1));
    final sync = MockSyncService();
    when(() => sync.status).thenReturn(const SyncStatus());
    final consent = MockAnalyticsConsentService();
    when(() => consent.consent).thenReturn(AnalyticsConsent.unavailable);
    final accountScreen = AccountCubit(MockAuthService(), sync, consent, service);
    addTearDown(accountScreen.close);

    await tester.pumpApp(
      BlocProvider<AccountCubit>.value(value: accountScreen, child: const AccountView()),
    );
    await tapExport(tester);
    Navigator.of(
      tester.element(find.byType(AccountView)),
    ).push(MaterialPageRoute<void>(builder: (context) => subject()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tapExport(tester);
    await settleIo(tester, () => share.shared.isNotEmpty && !account.state.isExporting);
    final shared = File(share.shared.single.files!.single.path);

    whole.complete(Uint8List(1));
    await settleIo(tester, () => !accountScreen.state.isExporting);

    expect(accountScreen.state.isExporting, isFalse);
    expect(share.shared, hasLength(1));
    expect(shared.existsSync(), isTrue);
  });
}
