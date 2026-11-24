import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:rewizyta/pages/today/today_page.dart';

part 'today_route.g.dart';

@TypedGoRoute<TodayRoute>(path: '/today')
final class const TodayRoute() extends GoRouteData with $TodayRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const TodayPage();
}
