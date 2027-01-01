import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/common/contact_email.dart';
import 'package:rewizyta/pages/shell/app_shell.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../helpers/fake_url_launcher.dart';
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
    const offline = AppConnectionState(banner: ConnectionBanner.offline);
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
      find.ancestor(of: find.text(banner), matching: find.byType(Material)).first,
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

      await emit(
        tester,
        const AppConnectionState(banner: ConnectionBanner.offline, pendingCount: 2),
      );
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
      await pumpTab(
        tester,
        initial: const AppConnectionState(banner: ConnectionBanner.offline, pendingCount: 2),
      );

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
        initial: const AppConnectionState(banner: ConnectionBanner.offline, pendingCount: 12),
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

  group('the tab bar at 360 px', () {
    // With the test font every glyph is a square and the labels wrap.
    setUpAll(() async {
      final sans = FontLoader(AppFonts.sans);
      for (final weight in ['Regular', 'SemiBold']) {
        sans.addFont(rootBundle.load('assets/fonts/IBMPlexSans-$weight.ttf'));
      }
      await sans.load();
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('keeps every label clear of its lower edge at $scale', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(360, 800);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpApp(
          AppShell(current: AppTab.today, onSelect: (_) {}, child: const Scaffold()),
        );

        final bar = tester.getRect(find.byType(NavigationBar));
        final l10n = tester.element(find.byType(AppShell)).l10n;
        for (final tab in AppTab.values) {
          final label = tester.getRect(find.text(tab.label(l10n)));
          expect(label.top, greaterThanOrEqualTo(bar.top));
          expect(label.left, greaterThanOrEqualTo(bar.left));
          expect(label.right, lessThanOrEqualTo(bar.right));
          expect(label.bottom, lessThanOrEqualTo(bar.bottom - 4), reason: tab.name);
        }
      });
    }
  });

  group('a refused change', () {
    const refused = AppConnectionState(banner: ConnectionBanner.refused, pendingCount: 1);
    late FakeUrlLauncher launcher;

    setUp(() => UrlLauncherPlatform.instance = launcher = FakeUrlLauncher());

    Future<void> pump(
      WidgetTester tester, {
      AppConnectionState state = refused,
      double textScale = 1,
    }) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(360, 800);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpApp(
        AppShell(current: AppTab.clients, onSelect: (_) {}, child: const Scaffold()),
        connection: connectionCubit(state),
      );
    }

    String sentence(WidgetTester tester) =>
        tester.element(find.byType(AppShell)).l10n.syncRejectedBanner(contactEmail);

    Finder notice(WidgetTester tester) => find.text(sentence(tester), findRichText: true);

    testWidgets('S453: shows the notice, read aloud once as a link', (tester) async {
      await pump(tester);

      expect(find.text('Bez zasięgu. Wszystko działa.'), findsNothing);
      expect(find.textContaining('do wysłania'), findsNothing);
      expect(
        tester.getSemantics(notice(tester)),
        isSemantics(
          label: sentence(tester),
          isLiveRegion: true,
          isLink: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('S453: the offline banner comes first', (tester) async {
      await pump(tester, state: const AppConnectionState(banner: ConnectionBanner.offline));

      expect(find.text('Bez zasięgu. Wszystko działa.'), findsOneWidget);
      expect(notice(tester), findsNothing);
    });

    testWidgets('the address is underlined in the colour of the text', (tester) async {
      await pump(tester);

      final text = tester.widget<RichText>(notice(tester)).text;
      final spans = <TextStyle?>[];
      text.visitChildren((span) {
        if (span is TextSpan && span.text == contactEmail) spans.add(span.style);
        return true;
      });
      final banner = tester.element(find.byType(AppShell)).colorScheme.onInverseSurface;
      expect(spans.single?.decorationColor, banner);
    });

    testWidgets('a tap opens the mail app', (tester) async {
      await pump(tester);

      await tester.tap(notice(tester));
      await tester.pump();

      expect(launcher.launched, ['mailto:$contactEmail']);
    });

    testWidgets('without a mail app a snackbar says so', (tester) async {
      launcher.fails = true;
      await pump(tester);

      await tester.tap(notice(tester));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(
        find.text(tester.element(find.byType(AppShell)).l10n.mailLaunchFailed(contactEmail)),
        findsOneWidget,
      );
    });

    testWidgets('large text wraps and the target stays big enough', (tester) async {
      await pump(tester, textScale: 2);

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(InkWell).first).height,
        greaterThanOrEqualTo(kMinInteractiveDimension),
      );
    });
  });
}
