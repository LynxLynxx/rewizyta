import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/open_client_requests.dart';
import 'package:rewizyta/pages/clients/client_detail_page.dart';
import 'package:rewizyta/pages/clients/client_form_page.dart';
import 'package:rewizyta/router/app_router_factory.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

import '../../helpers/idle_account_cubit.dart';
import '../../helpers/pump_app.dart';

class MockTodayCubit() extends MockCubit<TodayState> implements TodayCubit;

class MockClientDetailCubit() extends MockCubit<ClientDetailState> implements ClientDetailCubit;

class MockClientFormCubit() extends MockCubit<ClientFormState> implements ClientFormCubit;

class MockSignInCubit() extends MockCubit<SignInState> implements SignInCubit;

class MockRestoreCubit() extends MockCubit<RestoreState> implements RestoreCubit;

class MockOnboardingCubit() extends MockCubit<OnboardingState> implements OnboardingCubit;

class MockSessionCubit() extends MockCubit<SessionState> implements SessionCubit;

class MockClientsService() extends Mock implements ClientsService;

class _TestDependencies() extends DependencyProvider {
  void factory<T extends Object>(T Function() create) => registerFactory<T>(create);
}

const _channel = MethodChannel('org.rsapps.rewizyta/open_client');
const _jan = '3f2b8c1e-9a4d-4e2a-b7c6-0d1e2f3a4b5c';
const _adam = '7a1c9d2b-1111-4222-8333-444455556666';

void main() {
  late MockClientsService clients;
  late StreamController<ClientDetailSignal> signals;
  late List<String> opened;
  late List<String> calls;
  Object? waiting;

  setUp(() {
    clients = MockClientsService();
    signals = StreamController.broadcast();
    opened = [];
    calls = [];
    waiting = null;

    final today = MockTodayCubit();
    when(() => today.state).thenReturn(const TodayState());
    when(() => today.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => today.signalStream).thenAnswer((_) => const Stream.empty());
    final signIn = MockSignInCubit();
    when(() => signIn.state).thenReturn(const SignInState());
    when(() => signIn.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => signIn.signalStream).thenAnswer((_) => const Stream.empty());
    final restore = MockRestoreCubit();
    when(() => restore.state).thenReturn(const RestoreRunning());
    final onboarding = MockOnboardingCubit();
    when(() => onboarding.state).thenReturn(const OnboardingState());
    when(onboarding.init).thenAnswer((_) async {});
    when(() => onboarding.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => onboarding.signalStream).thenAnswer((_) => const Stream.empty());
    final form = MockClientFormCubit();
    when(() => form.state).thenReturn(const ClientFormState());
    when(() => form.init(any())).thenAnswer((_) async {});
    when(() => form.errorStream).thenAnswer((_) => const Stream.empty());
    when(() => form.signalStream).thenAnswer((_) => const Stream.empty());

    _TestDependencies()
      ..factory<TodayCubit>(() => today)
      ..factory<SignInCubit>(() => signIn)
      ..factory<RestoreCubit>(() => restore)
      ..factory<OnboardingCubit>(() => onboarding)
      ..factory<ClientFormCubit>(() => form)
      ..factory<AccountCubit>(idleAccountCubit)
      ..factory<ClientDetailCubit>(() {
        final detail = MockClientDetailCubit();
        when(() => detail.state).thenReturn(const ClientDetailState());
        when(() => detail.init(any())).thenAnswer((invocation) {
          opened.add(invocation.positionalArguments.single as String);
        });
        when(() => detail.errorStream).thenAnswer((_) => const Stream.empty());
        when(() => detail.signalStream).thenAnswer((_) => signals.stream);
        return detail;
      });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      null,
    );
    _channel.setMethodCallHandler(null);
    await signals.close();
    await Dependencies.instance.reset;
  });

  /// Lets a page transition finish; the card's spinner never settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// Kotlin holds [waiting] for `take`, which answers it once.
  void mockKotlin(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      final id = waiting;
      waiting = null;
      return id;
    });
  }

  /// The app with its router, started as bootstrap starts it.
  Future<GoRouter> start(WidgetTester tester, {SessionCubit? session}) async {
    mockKotlin(tester);
    final router = AppRouterFactory.create(session: session);
    addTearDown(router.dispose);
    // Before the first frame, as bootstrap calls it right after runApp.
    unawaited(
      OpenClientRequests(router: router, session: session, clients: clients).start(),
    );
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));
    await settle(tester);
    return router;
  }

  /// Kotlin's `open` while the app runs.
  Future<void> open(WidgetTester tester, Object? id) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall('open', id)),
      (_) {},
    );
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  String card(String id) => ClientDetailRoute(id: id).location;

  testWidgets('S371: an id at start opens the client, and back leads to the start screen', (
    tester,
  ) async {
    waiting = _jan;
    final router = await start(tester);

    expect(calls, ['take']);
    expect(router.state.uri.path, card(_jan));
    expect(opened, [_jan]);

    await back(tester);

    expect(router.state.uri.path, '/today');
  });

  testWidgets('S371: an id while the app runs opens the client', (tester) async {
    final router = await start(tester);
    expect(router.state.uri.path, '/today');

    await open(tester, _jan);

    expect(router.state.uri.path, card(_jan));
    expect(opened, [_jan]);
  });

  testWidgets('S371: anything but a UUID is ignored', (tester) async {
    waiting = '../more';
    final router = await start(tester);

    for (final id in <Object?>[null, '', 'new', '$_jan/edit', '$_jan\n', 42]) {
      await open(tester, id);
    }

    expect(router.state.uri.path, '/today');
    expect(opened, isEmpty);
  });

  testWidgets('S371: take with nothing opens nothing', (tester) async {
    final router = await start(tester);

    expect(calls, ['take']);
    expect(router.state.uri.path, '/today');
  });

  testWidgets('S371: a PlatformException from take is logged by type only', (tester) async {
    final log = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => log.add(message);
    final router = AppRouterFactory.create();
    addTearDown(router.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _channel,
      (call) async => throw PlatformException(code: 'x', message: _jan),
    );
    await tester.pumpWidget(App(router: router, connection: connectionCubit()));

    unawaited(OpenClientRequests(router: router, session: null, clients: clients).start());
    await settle(tester);
    debugPrint = print;

    expect(log, ['Open client request failed: PlatformException']);
    expect(router.state.uri.path, '/today');
  });

  testWidgets('S372: an unsaved form is still there after back', (tester) async {
    final router = await start(tester);
    unawaited(router.push(const ClientNewRoute().location));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'Jan Kowalski');

    await open(tester, _jan);
    expect(router.state.uri.path, card(_jan));

    await back(tester);
    expect(router.state.uri.path, const ClientNewRoute().location);
    expect(find.byType(ClientFormView), findsOneWidget);
    expect(find.text('Jan Kowalski'), findsOneWidget);
  });

  testWidgets('S372: an open sheet is still there after back', (tester) async {
    final router = await start(tester);
    showModalBottomSheet<void>(
      context: router.routerDelegate.navigatorKey.currentContext!,
      builder: (context) => const Text('sheet'),
    ).ignore();
    await settle(tester);

    await open(tester, _jan);
    expect(find.byType(ClientDetailView), findsOneWidget);
    expect(find.text('sheet'), findsNothing);

    await back(tester);
    expect(find.byType(ClientDetailView), findsNothing);
    expect(find.text('sheet'), findsOneWidget);
  });

  testWidgets('S372: the card on top is not opened again, another client is', (tester) async {
    final router = await start(tester);

    await open(tester, _jan);
    await open(tester, _jan);
    expect(opened, [_jan]);

    await open(tester, _adam);
    expect(opened, [_jan, _adam]);

    await back(tester);
    expect(router.state.uri.path, card(_jan));
    await back(tester);
    expect(router.state.uri.path, '/today');
  });

  testWidgets('a client deleted on the card opened this way can be restored', (tester) async {
    when(() => clients.restoreClient(any())).thenAnswer((_) async {});
    final router = await start(tester);
    await open(tester, _jan);

    signals.add(ClientDetailSignal.deleted);
    await settle(tester);
    expect(router.state.uri.path, '/today');

    final l10n = lookupAppLocalizations(const Locale('pl'));
    await tester.tap(find.text(l10n.undo));
    await tester.pump();

    verify(() => clients.restoreClient(_jan)).called(1);
  });

  group('S373: the gate', () {
    MockSessionCubit sessionCubit(SessionGate gate, {Stream<SessionState>? changes}) {
      final session = MockSessionCubit();
      whenListen(
        session,
        changes ?? const Stream<SessionState>.empty(),
        initialState: SessionState(gate: gate),
      );
      return session;
    }

    testWidgets('a request made while the app starts opens once it is ready', (tester) async {
      waiting = _jan;
      final router = await start(tester, session: sessionCubit(SessionGate.ready));

      expect(router.state.uri.path, card(_jan));
    });

    for (final gate in [SessionGate.signedOut, SessionGate.restoring, SessionGate.onboarding]) {
      testWidgets('${gate.name} drops the request, also after a later sign-in', (tester) async {
        final changes = StreamController<SessionState>.broadcast();
        addTearDown(changes.close);
        final session = sessionCubit(gate, changes: changes.stream);
        waiting = _jan;
        final router = await start(tester, session: session);
        await open(tester, _adam);
        expect(router.canPop(), isFalse);

        changes.add(const SessionState(gate: SessionGate.ready));
        await settle(tester);

        expect(opened, isEmpty);
        expect(router.state.uri.path, isNot(card(_jan)));
        expect(router.state.uri.path, isNot(card(_adam)));
      });
    }
  });
}
