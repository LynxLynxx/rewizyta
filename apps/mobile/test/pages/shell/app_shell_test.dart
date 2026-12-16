import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/shell/app_shell.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('shows the text tabs, Dziś first, and reports a tap', (tester) async {
    final selected = <AppTab>[];

    await tester.pumpApp(
      AppShell(current: AppTab.clients, onSelect: selected.add, child: const Text('content')),
    );
    await tester.tap(find.text('Terminy'));

    expect(find.text('content'), findsOneWidget);
    expect(find.text('Klienci'), findsOneWidget);
    expect(find.text('Więcej'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    expect(selected, [AppTab.due]);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2);
    expect(
      tester.getTopLeft(find.text('Dziś')).dx,
      lessThan(tester.getTopLeft(find.text('Terminy')).dx),
    );
  });

  testWidgets('marks the current tab selected for screen readers', (tester) async {
    await tester.pumpApp(
      AppShell(current: AppTab.due, onSelect: (_) {}, child: const SizedBox()),
    );

    expect(
      tester.getSemantics(find.text('Terminy')),
      isSemantics(isSelected: true, isButton: true),
    );
  });

  // The shell as `Routes` wires it, with a stub page per tab and one route
  // pushed inside Więcej.
  Future<GoRouter> pumpShell(
    WidgetTester tester,
    String location, {
    ConnectionCubit? connection,
  }) async {
    GoRoute page(String path, {List<RouteBase> routes = const []}) => GoRoute(
      path: path,
      builder: (context, state) => Text('page $path'),
      routes: routes,
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => AppShell(
            current: AppTab.values[shell.currentIndex],
            onSelect: (tab) => shell.goBranch(tab.index),
            child: shell,
          ),
          branches: [
            StatefulShellBranch(routes: [page('/today')]),
            StatefulShellBranch(routes: [page('/due')]),
            StatefulShellBranch(routes: [page('/clients')]),
            StatefulShellBranch(
              routes: [
                page('/more', routes: [page('services')]),
              ],
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(App(router: router, connection: connection ?? connectionCubit()));
    await tester.pumpAndSettle();
    return router;
  }

  group('back', () {
    testWidgets('on a tab root goes to Dziś', (tester) async {
      final router = await pumpShell(tester, '/due');

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/today');
      expect(find.text('page /today'), findsOneWidget);
    });

    testWidgets('pops a route pushed inside a tab first', (tester) async {
      final router = await pumpShell(tester, '/more');
      unawaited(router.push<void>('/more/services'));
      await tester.pumpAndSettle();

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();

      expect(router.state.uri.path, '/more');
      expect(find.text('page /more'), findsOneWidget);
    });

    testWidgets('on Dziś leaves the app', (tester) async {
      final router = await pumpShell(tester, '/today');

      expect(await tester.binding.handlePopRoute(), isFalse);
      expect(router.state.uri.path, '/today');
    });
  });

  group('offline', () {
    const banner = 'Bez zasięgu. Wszystko działa.';
    const offline = AppConnectionState(isOffline: true);
    const statusBar = 24.0;
    late StreamController<AppConnectionState> states;

    setUp(() => states = StreamController<AppConnectionState>.broadcast());
    tearDown(() => states.close());

    ConnectionCubit connection([AppConnectionState initial = const AppConnectionState()]) {
      final cubit = connectionCubit();
      whenListen(cubit, states.stream, initialState: initial);
      return cubit;
    }

    /// A phone with a status bar, showing a tab with an app bar and a list.
    Future<void> pumpTab(
      WidgetTester tester, {
      AppConnectionState initial = const AppConnectionState(),
      double textScale = 1,
    }) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 800)
        ..padding = const FakeViewPadding(top: statusBar);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpApp(
        AppShell(
          current: AppTab.clients,
          onSelect: (_) {},
          child: Scaffold(
            appBar: AppBar(title: const Text('title')),
            body: ListView.builder(itemBuilder: (context, index) => Text('row $index')),
          ),
        ),
        connection: connection(initial),
      );
    }

    Future<void> emit(WidgetTester tester, AppConnectionState state) async {
      states.add(state);
      await tester.pump();
      await tester.pump();
    }

    /// The painted banner, without its margin.
    Rect bannerRect(WidgetTester tester) => tester.getRect(
      find.ancestor(of: find.text(banner), matching: find.byType(DecoratedBox)).first,
    );

    testWidgets('the banner pushes the page down, under the status bar, and goes with the '
        'connection back', (tester) async {
      await pumpTab(tester);
      final appBar = find.byType(AppBar);
      final online = tester.getRect(appBar);
      expect(find.text(banner), findsNothing);
      expect(online, const Rect.fromLTWH(0, 0, 360, statusBar + kToolbarHeight));

      await emit(tester, offline);

      expect(bannerRect(tester).top, statusBar + AppSpacing.xs);
      expect(tester.getRect(appBar).top, bannerRect(tester).bottom);
      // The banner has taken the status bar's padding.
      expect(tester.getSize(appBar).height, kToolbarHeight);

      await emit(tester, const AppConnectionState());

      expect(find.text(banner), findsNothing);
      expect(tester.getRect(appBar), online);
    });

    testWidgets('the page keeps its scroll position through the change', (tester) async {
      await pumpTab(tester);
      final list = tester.state<ScrollableState>(find.byType(Scrollable));
      list.position.jumpTo(500);

      for (final state in const [offline, AppConnectionState()]) {
        await emit(tester, state);

        expect(tester.state<ScrollableState>(find.byType(Scrollable)), same(list));
        expect(list.position.pixels, 500);
      }
    });

    testWidgets('the count follows the outbox and is left out at zero', (tester) async {
      await pumpTab(tester, initial: offline);
      expect(find.textContaining('do wysłania'), findsNothing);

      await emit(tester, const AppConnectionState(isOffline: true, pendingCount: 2));
      expect(find.text('2 do wysłania'), findsOneWidget);

      await emit(tester, const AppConnectionState(pendingCount: 2));
      expect(find.textContaining('do wysłania'), findsNothing);
    });

    testWidgets('an offline start shows the banner, with dark status bar icons', (tester) async {
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);

      await pumpTab(tester, initial: offline);

      expect(find.text(banner), findsOneWidget);
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    });

    testWidgets('every tab has the banner', (tester) async {
      final router = await pumpShell(tester, '/today', connection: connection(offline));

      for (final path in ['/today', '/due', '/clients', '/more', '/more/services']) {
        router.go(path);
        await tester.pumpAndSettle();

        expect(find.text('page $path'.replaceFirst('/more/', '')), findsOneWidget);
        expect(find.text(banner), findsOneWidget);
      }
    });

    testWidgets('screen readers announce the sentence, not every new count', (tester) async {
      await pumpTab(tester, initial: const AppConnectionState(isOffline: true, pendingCount: 2));

      expect(
        tester.getSemantics(find.text(banner)),
        isSemantics(label: banner, isLiveRegion: true),
      );
      expect(
        tester.getSemantics(find.text('2 do wysłania')),
        isSemantics(label: '2 do wysłania', isLiveRegion: false),
      );
    });

    testWidgets('large text wraps inside the banner', (tester) async {
      await pumpTab(
        tester,
        initial: const AppConnectionState(isOffline: true, pendingCount: 12),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      final box = bannerRect(tester);
      final text = tester.getRect(find.text(banner));
      final count = tester.getRect(find.text('12 do wysłania'));
      expect(box.expandToInclude(text).expandToInclude(count), box);
      expect(count.top, greaterThanOrEqualTo(text.bottom));
      expect(tester.getRect(find.byType(AppBar)).top, box.bottom);
    });
  });
}
