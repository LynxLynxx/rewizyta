import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/settings/settings_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Ustawienia: the account's profile as a form. It reads the profile once
/// when it opens; a pull that arrives while the form is open does not
/// overwrite what is being typed.
class SettingsCubit(final ProfileService _profileService)
    extends Cubit<SettingsState>
    with
        BlocErrorEmitterMixin<SettingsState>,
        BlocSignalEmitterMixin<SettingsSignal, SettingsState> {
  this : super(const SettingsState());

  Future<void> init() async {
    try {
      final profile = await _profileService.watch().first;
      if (isClosed) return;
      if (profile == null) {
        emit(const SettingsState(isLoading: false));
        return;
      }
      emit(
        SettingsState(
          isLoading: false,
          hasProfile: true,
          businessName: profile.businessName ?? '',
          ownerName: profile.ownerName ?? '',
          phone: profile.phone == null ? '' : formatPhone(profile.phone!),
          template: profile.smsTemplate,
          offsets: profile.reminderOffsetsDays,
          workStart: _hourMinute(profile.workStart),
          workEnd: _hourMinute(profile.workEnd),
          slotsPerDay: '${profile.slotsPerDay}',
          slotMinutes: '${profile.slotMinutes}',
          travelSpeed: '${profile.travelSpeedKmh}',
        ),
      );
    } on Exception catch (error) {
      if (isClosed) return;
      emit(const SettingsState(isLoading: false));
      emitError(LocalizedException.create(error));
    }
  }

  void update({
    String? businessName,
    String? ownerName,
    String? phone,
    String? template,
    String? workStart,
    String? workEnd,
    String? slotsPerDay,
    String? slotMinutes,
    String? travelSpeed,
  }) {
    emit(
      state.copyWith(
        businessName: businessName,
        ownerName: ownerName,
        phone: phone,
        template: template,
        workStart: workStart,
        workEnd: workEnd,
        slotsPerDay: slotsPerDay,
        slotMinutes: slotMinutes,
        travelSpeed: travelSpeed,
        error: const Optional.empty(),
      ),
    );
  }

  /// Adds `{placeholder}` to the end of the template, after a space.
  void addPlaceholder(String placeholder) {
    final template = state.template;
    final separator = template.isEmpty || template.endsWith(' ') ? '' : ' ';
    emit(
      state.copyWith(
        template: '$template$separator{$placeholder}',
        error: const Optional.empty(),
        fieldsVersion: state.fieldsVersion + 1,
      ),
    );
  }

  /// Turns the reminder [days] before the due date on or off. The last one
  /// stays: a reminder that never goes out is not a setting.
  void toggleOffset(int days) {
    final offsets =
        state.offsets.contains(days)
              ? [
                  for (final offset in state.offsets)
                    if (offset != days) offset,
                ]
              : [...state.offsets, days]
          ..sort((a, b) => b.compareTo(a));
    if (offsets.isEmpty) return;
    emit(state.copyWith(offsets: offsets, error: const Optional.empty()));
  }

  Future<void> save() async {
    if (!state.canSave) return;
    emit(state.copyWith(isSaving: true));
    try {
      await _profileService.save(
        businessName: state.businessName,
        ownerName: state.ownerName,
        phone: state.phone,
        smsTemplate: state.template,
        reminderOffsetsDays: state.offsets,
        workStart: state.workStart,
        workEnd: state.workEnd,
        slotsPerDay: state.slotsPerDayNumber!,
        slotMinutes: state.slotMinutesNumber!,
        travelSpeedKmh: state.travelSpeedNumber!,
      );
      if (isClosed) return;
      emit(state.copyWith(isSaving: false));
      emitSignal(SettingsSignal.saved);
    } on ProfileValidationException catch (exception) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false, error: Optional(exception.error)));
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
    }
  }

  /// `08:00:00` → `08:00`.
  static String _hourMinute(String time) => time.length >= 5 ? time.substring(0, 5) : time;
}
