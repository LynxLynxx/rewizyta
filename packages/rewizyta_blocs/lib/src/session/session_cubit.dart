import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/session/session_state.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// App-wide: drives the router's gate. Starts from the session persisted on
/// the phone and the account its database holds, both known without the
/// network, so the first screen is right with no splash; then follows every
/// change. Only a sign-out from the server ends a session: an offline start
/// with an expired token stays signed in.
/// Not `final`: widget tests mock cubits.
class SessionCubit(final AuthService _authService, final SyncService _syncService)
    extends Cubit<SessionState>
    with SubscriptionManagerMixin<SessionState> {
  this : super(_stateOf(_authService, _syncService));

  void init() {
    // Either event re-reads both services, never the event's payload, so the
    // session and the restore state never disagree for a frame.
    subscribe(#session, _authService.watchSession(), (_) => _update());
    subscribe(#sync, _syncService.watchStatus(), (_) => _update());
  }

  void _update() => emit(_stateOf(_authService, _syncService));

  static SessionState _stateOf(AuthService auth, SyncService sync) => SessionState(
    gate: auth.session == null
        ? SessionGate.signedOut
        : !sync.isRestored
        ? SessionGate.restoring
        : sync.status.needsOnboarding
        ? SessionGate.onboarding
        : SessionGate.ready,
  );
}
