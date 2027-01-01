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
          home: PlannerSettings.fromProfile(profile).home,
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
    String? homeAddress,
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
        homeAddress: homeAddress,
        error: const Optional.empty(),
      ),
    );
  }

  /// "Ustaw": looks up the typed address and makes it the home. The field
  /// empties, since only the coordinates are kept, unless it was edited while
  /// the lookup ran: that text stays, and saving asks for it to be set.
  /// Offline goes to the error channel; an address not found is the field's
  /// verdict.
  Future<void> locateHome() async {
    if (!state.canLocateHome) return;
    final query = state.homeAddress;
    emit(state.copyWith(isLocatingHome: true, error: const Optional.empty()));
    try {
      final home = await _profileService.locateHome(query);
      if (isClosed) return;
      final unchanged = state.homeAddress == query;
      emit(
        state.copyWith(
          home: Optional(home),
          isLocatingHome: false,
          homeAddress: unchanged ? '' : null,
          homeFieldVersion: unchanged ? state.homeFieldVersion + 1 : null,
        ),
      );
    } on ProfileValidationException catch (exception) {
      if (isClosed) return;
      // The verdict belongs to the text looked up, not to one typed since.
      final unchanged = state.homeAddress == query;
      emit(
        state.copyWith(
          isLocatingHome: false,
          error: unchanged ? Optional(exception.error) : null,
        ),
      );
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isLocatingHome: false));
      emitError(LocalizedException.create(error));
    }
  }

  /// "Usuń": the day starts at its first stop again, once saved. Not while a
  /// lookup runs, whose result would put a home back.
  void clearHome() {
    if (state.isLocatingHome) return;
    emit(state.copyWith(home: const Optional.empty()));
  }

  /// Adds `{placeholder}` to the end of the template, after a space.
  void addPlaceholder(String placeholder) {
    final template = state.template;
    final separator = template.isEmpty || template.endsWith(' ') ? '' : ' ';
    final grown = '$template$separator{$placeholder}';
    if (grown.runes.length > Profile.maxTemplateLength) return;
    emit(
      state.copyWith(
        template: grown,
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
    // A typed address that was never located would be dropped silently.
    if (state.homeAddress.trim().isNotEmpty) {
      emit(state.copyWith(error: const Optional(ProfileValidationError.homePending)));
      return;
    }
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
        home: state.home,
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
