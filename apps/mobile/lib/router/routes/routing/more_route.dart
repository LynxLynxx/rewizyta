import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show LicensePage;
import 'package:rewizyta/pages/account/account_page.dart';
import 'package:rewizyta/pages/catalog/catalog_page.dart';
import 'package:rewizyta/pages/month/month_page.dart';
import 'package:rewizyta/pages/more/more_page.dart';
import 'package:rewizyta/pages/reminders/reminders_page.dart';
import 'package:rewizyta/pages/settings/settings_page.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

part 'more_route.g.dart';

// The settings screens stay inside the tab, under the tab bar; their sheets
// cover it (`useRootNavigator`).
@TypedGoRoute<MoreRoute>(
  path: '/more',
  routes: [
    TypedGoRoute<RemindersRoute>(path: 'reminders'),
    TypedGoRoute<CatalogRoute>(path: 'services'),
    TypedGoRoute<MonthRoute>(path: 'summary'),
    TypedGoRoute<AccountRoute>(path: 'account'),
    TypedGoRoute<SettingsRoute>(path: 'settings'),
    TypedGoRoute<LicensesRoute>(path: 'licenses'),
  ],
)
final class const MoreRoute() extends GoRouteData with $MoreRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const MorePage();
}

final class const RemindersRoute() extends GoRouteData with $RemindersRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const RemindersPage();
}

final class const CatalogRoute() extends GoRouteData with $CatalogRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const CatalogPage();
}

final class const MonthRoute() extends GoRouteData with $MonthRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const MonthPage();
}

final class const AccountRoute() extends GoRouteData with $AccountRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const AccountPage();
}

final class const SettingsRoute() extends GoRouteData with $SettingsRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const SettingsPage();
}

final class const LicensesRoute() extends GoRouteData with $LicensesRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) =>
      LicensePage(applicationName: context.l10n.appTitle);
}
