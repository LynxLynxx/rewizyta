import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:rewizyta/router/root_navigator_key.dart';
import 'package:rewizyta/router/routes/routing/onboarding_route.dart';
import 'package:rewizyta/router/routes/routing/restore_route.dart';
import 'package:rewizyta/router/routes/routing/routes.dart';
import 'package:rewizyta/router/routes/routing/sign_in_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Builds the app's [GoRouter] from [Routes].
///
/// With a `session` cubit (a build with a backend) the session gate is on:
/// no session goes to Logowanie, a session whose account's data the phone
/// does not hold yet goes to the restore screen, an account that never had a
/// catalogue goes to the first-run screen, and the app opens otherwise; every
/// change re-runs the redirect. Without one (a build without a backend, and
/// widget tests of other screens) there is no gate.
abstract final class AppRouterFactory() {
  static GoRouter create({String? initialLocation, SessionCubit? session}) {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: initialLocation ?? Routes.initialLocation,
      routes: Routes.routes,
      refreshListenable: session == null ? null : _SessionListenable(session),
      redirect: session == null
          ? null
          : (context, state) =>
                sessionRedirect(gate: session.state.gate, location: state.matchedLocation),
    );
  }
}

/// Where the gate sends [location]: null to stay. Logowanie and the restore
/// screen are reached only through the gate, so a ready session leaves both;
/// it stays on the first-run screen, which the More tab opens too.
@visibleForTesting
String? sessionRedirect({required SessionGate gate, required String location}) {
  final signIn = const SignInRoute().location;
  final restore = const RestoreRoute().location;
  final target = switch (gate) {
    SessionGate.signedOut => signIn,
    SessionGate.restoring => restore,
    SessionGate.onboarding => const OnboardingRoute().location,
    SessionGate.ready => location == signIn || location == restore ? Routes.initialLocation : null,
  };
  return target == location ? null : target;
}

/// Re-runs the redirect on every session change. Lives as long as the
/// session cubit: its stream closes with it.
final class _SessionListenable(SessionCubit session) extends ChangeNotifier {
  this {
    session.stream.listen((_) => notifyListeners());
  }
}
