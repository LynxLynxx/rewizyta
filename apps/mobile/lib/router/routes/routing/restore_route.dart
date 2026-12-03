import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:rewizyta/pages/restore/restore_page.dart';

part 'restore_route.g.dart';

// Outside the tab shell: no tab bar before the account's data is here. Only
// the session gate in AppRouterFactory sends anyone here.
@TypedGoRoute<RestoreRoute>(path: '/restore')
final class const RestoreRoute() extends GoRouteData with $RestoreRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const RestorePage();
}
