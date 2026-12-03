import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:rewizyta/pages/sign_in/sign_in_page.dart';

part 'sign_in_route.g.dart';

// Outside the tab shell: no tab bar before there is an account. Only the
// session gate in AppRouterFactory sends anyone here.
@TypedGoRoute<SignInRoute>(path: '/sign-in')
final class const SignInRoute() extends GoRouteData with $SignInRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const SignInPage();
}
