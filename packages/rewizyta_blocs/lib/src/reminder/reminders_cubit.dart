import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/subscription_manager_mixin.dart';
import 'package:rewizyta_blocs/src/reminder/reminders_state.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The SMS reminders screen: whether the automatic reminders go out, and their switch.
/// Reactive, so a change saved in Settings or pulled from the server shows.
class RemindersCubit(final ProfileService _profileService, {DateTime Function()? now})
    extends Cubit<RemindersState>
    with SubscriptionManagerMixin<RemindersState>, BlocErrorEmitterMixin<RemindersState> {
  this : super(const RemindersState());

  final DateTime Function() _now = now ?? DateTime.now;

  void init() {
    subscribe(
      #profile,
      _profileService.watch(),
      (profile) {
        if (isClosed) return;
        emit(
          state.copyWith(
            screen: profile == null ? RemindersScreen.noProfile : RemindersScreen.ready,
            settings: Optional(
              profile == null
                  ? null
                  : RemindersSettingsViewModel.fromDomain(profile, today: calendarDay(_now())),
            ),
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        if (isClosed) return;
        // After the first answer the screen stays as it is.
        if (state.screen == RemindersScreen.loading) {
          emit(state.copyWith(screen: RemindersScreen.failed));
        }
        emitError(LocalizedException.create(error));
      },
    );
  }

  /// Writes the switch. What it shows follows the profile stream, not this call.
  /// Does nothing while a write runs: two at once can lose the last choice.
  Future<void> setEnabled({required bool enabled}) async {
    if (state.isSaving) return;
    emit(state.copyWith(isSaving: true));
    try {
      await _profileService.setRemindersEnabled(enabled: enabled);
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    } finally {
      if (!isClosed) emit(state.copyWith(isSaving: false));
    }
  }
}
