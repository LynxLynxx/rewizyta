import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:rewizyta/pages/onboarding/onboarding_page.dart';

part 'onboarding_route.g.dart';

// Outside the tab shell: the first run has no tab bar.
@TypedGoRoute<OnboardingRoute>(path: '/onboarding')
final class const OnboardingRoute() extends GoRouteData with $OnboardingRoute {
  @override
  Widget build(BuildContext context, GoRouterState state) => const OnboardingPage();
}
