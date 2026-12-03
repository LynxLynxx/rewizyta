import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/session/session_state.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// App-wide: drives the router's gate. Starts from the session persisted on
/// the phone, known without the network, so the first screen is right with no
/// splash; then follows every change. Only a sign-out from the server ends a
/// session: an offline start with an expired token stays signed in.
/// Not `final`: widget tests mock cubits.
class SessionCubit(final AuthService _authService)
    extends Cubit<SessionState>
    with SubscriptionManagerMixin<SessionState> {
  this : super(SessionState(isSignedIn: _authService.session != null));

  void init() {
    subscribe(#session, _authService.watchSession(), (session) {
      emit(SessionState(isSignedIn: session != null));
    });
  }
}
