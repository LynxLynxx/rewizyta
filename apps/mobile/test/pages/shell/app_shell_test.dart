import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/app.dart';
import 'package:rewizyta/pages/shell/app_shell.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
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

  group('back', () {
    // The shell as `Routes` wires it, with a stub page per tab and one route
    // pushed inside Więcej.
    Future<GoRouter> pumpShell(WidgetTester tester, String location) async {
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
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light(),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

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
}
