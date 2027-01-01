import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/integrations/database_reset_notice.dart';
import 'package:rewizyta/app/integrations/encrypted_database.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class MockReportingService() extends Mock implements ReportingService;

class MockFlutterSecureStorage() extends Mock implements FlutterSecureStorage;

void main() {
  late MockReportingService reporting;
  late Map<String, String> keystore;
  late ValueNotifier<String?> redirect;
  late GoRouter router;

  final text = lookupAppLocalizations(const Locale('pl')).databaseResetNotice;

  setUpAll(() => registerFallbackValue(StackTrace.empty));

  setUp(() {
    keystore = {};
    FlutterSecureStorage.setMockInitialValues(keystore);
    reporting = MockReportingService();
    when(() => reporting.recordError(any(), any())).thenAnswer((_) async {});
    redirect = ValueNotifier(null);
    router = GoRouter(
      initialLocation: '/restore',
      refreshListenable: redirect,
      redirect: (context, state) => redirect.value,
      routes: [
        GoRoute(path: '/restore', builder: (context, state) => const SizedBox()),
        GoRoute(path: '/today', builder: (context, state) => const SizedBox()),
      ],
    );
  });

  tearDown(() {
    router.dispose();
    redirect.dispose();
  });

  Future<void> start(
    WidgetTester tester, {
    bool hasServer = true,
    FlutterSecureStorage? storage,
  }) async {
    await tester.pumpWidget(
      MaterialApp.router(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    final notice = storage == null
        ? DatabaseResetNotice(router: router, reporting: reporting, hasServer: hasServer)
        : DatabaseResetNotice(
            router: router,
            reporting: reporting,
            hasServer: hasServer,
            storage: storage,
          );
    addTearDown(notice.dispose);
    final started = notice.start();
    await tester.pumpAndSettle();
    // Still open while the dialog is.
    started.ignore();
  }

  Future<void> resume(WidgetTester tester) async {
    const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pumpAndSettle();
  }

  Future<String?> mark() => const FlutterSecureStorage().read(key: databaseResetKey);

  Future<void> setMark() => const FlutterSecureStorage().write(key: databaseResetKey, value: 'due');

  Future<void> tapOk(WidgetTester tester) async {
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
  }

  int reports() => verify(
    () => reporting.recordError(const DatabaseResetException(), any()),
  ).callCount;

  testWidgets('S437: without a mark nothing is shown or reported', (tester) async {
    await start(tester);
    await resume(tester);

    expect(find.byType(AppDialog), findsNothing);
    verifyZeroInteractions(reporting);
  });

  testWidgets('S437: a mark from an earlier engine shows the notice once', (tester) async {
    await setMark();

    await start(tester);
    expect(find.text(text), findsOneWidget);
    await resume(tester);
    expect(find.byType(AppDialog), findsOneWidget);
    await tapOk(tester);

    expect(find.byType(AppDialog), findsNothing);
    expect(await mark(), isNull);
    await resume(tester);
    expect(find.byType(AppDialog), findsNothing);
    expect(reports(), 1);
  });

  testWidgets('S437: a mark set while the app was away is found on the return', (tester) async {
    await start(tester);
    await setMark();

    await resume(tester);

    expect(find.text(text), findsOneWidget);
  });

  testWidgets('S437: a tap outside and back keep the notice open', (tester) async {
    await setMark();
    await start(tester);

    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text(text), findsOneWidget);
    expect(await mark(), isNotNull);
  });

  testWidgets('S437: a redirect under the notice does not lose it', (tester) async {
    await setMark();
    await start(tester);

    redirect.value = '/today';
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/today');
    expect(find.text(text), findsOneWidget);
    expect(await mark(), isNotNull);
    await tapOk(tester);
    expect(await mark(), isNull);
    expect(reports(), 1);
  });

  testWidgets('S437: without a server the error is reported and nothing shown', (tester) async {
    await setMark();

    await start(tester, hasServer: false);

    expect(find.byType(AppDialog), findsNothing);
    expect(await mark(), isNull);
    expect(reports(), 1);
  });

  testWidgets('S437: a mark that cannot be removed does not show the notice again', (
    tester,
  ) async {
    final storage = MockFlutterSecureStorage();
    var deletes = 0;
    when(() => storage.read(key: databaseResetKey)).thenAnswer((_) async => 'due');
    when(() => storage.delete(key: databaseResetKey)).thenAnswer((_) {
      deletes++;
      throw PlatformException(code: 'x');
    });
    await start(tester, storage: storage);
    await tapOk(tester);

    await resume(tester);

    expect(find.byType(AppDialog), findsNothing);
    expect(deletes, 2);
    expect(reports(), 1);
  });

  testWidgets('a keystore that cannot be read shows nothing and does not throw', (tester) async {
    final storage = MockFlutterSecureStorage();
    when(() => storage.read(key: databaseResetKey)).thenThrow(PlatformException(code: 'x'));

    await start(tester, storage: storage);

    expect(find.byType(AppDialog), findsNothing);
    expect(tester.takeException(), isNull);
    verifyZeroInteractions(reporting);
  });
}
