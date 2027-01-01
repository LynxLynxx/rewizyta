import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/connection/connection_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// App-wide: whether the phone is offline or a change was refused, and how many
/// changes wait for the connection. Not `final`: widget tests mock cubits.
class ConnectionCubit(final SyncService _syncService)
    extends Cubit<AppConnectionState>
    with SubscriptionManagerMixin<AppConnectionState> {
  this : super(_stateOf(_syncService.status));

  void init() {
    subscribe(#status, _syncService.watchStatus(), (status) => emit(_stateOf(status)));
  }

  static AppConnectionState _stateOf(SyncStatus status) => AppConnectionState(
    banner: switch (status) {
      SyncStatus(isOnline: false) => ConnectionBanner.offline,
      SyncStatus(hasRefusedChanges: true) => ConnectionBanner.refused,
      _ => ConnectionBanner.none,
    },
    pendingCount: status.pendingCount,
  );
}
