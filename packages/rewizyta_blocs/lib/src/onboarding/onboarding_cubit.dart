import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/onboarding/onboarding_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Pierwsze uruchomienie: the trades whose default services the catalogue
/// gets. It only adds; removing belongs to Usługi i cykle. It also saves the
/// business details, when the phone has a profile.
class OnboardingCubit(
  final CatalogService _catalogService,
  final ProfileService _profileService,
) extends Cubit<OnboardingState>
    with
        BlocErrorEmitterMixin<OnboardingState>,
        BlocSignalEmitterMixin<OnboardingSignal, OnboardingState> {
  this : super(const OnboardingState());

  /// Reads the trades the user already has and the profile, once.
  Future<void> init() async {
    final Set<TradeTemplate> owned;
    try {
      final trades = await _catalogService.watchTrades().first;
      owned = {for (final trade in trades) ?trade.template};
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false, pickedTrades: const {}, tradesFailed: true));
      emitError(LocalizedException.create(error));
      return;
    }
    if (isClosed) return;
    Profile? profile;
    try {
      profile = await _profileService.watch().first;
    } on Exception catch (error) {
      // The trades can still be started; only the fields are left out.
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
    if (isClosed) return;
    final phone = profile?.phone;
    emit(
      state.copyWith(
        isLoading: false,
        ownedTrades: owned,
        hasProfile: profile != null,
        businessName: profile?.businessName ?? '',
        ownerName: profile?.ownerName ?? '',
        phone: phone == null ? '' : formatPhone(phone),
      ),
    );
  }

  void update({String? businessName, String? ownerName, String? phone}) {
    emit(
      state.copyWith(
        businessName: businessName,
        ownerName: ownerName,
        phone: phone,
        error: const Optional.empty(),
      ),
    );
  }

  /// Ignored for an owned trade and while saving.
  void toggleTrade(TradeTemplate trade) {
    if (state.isSaving || state.tradesFailed || state.ownedTrades.contains(trade)) return;
    final picked = state.pickedTrades;
    emit(
      state.copyWith(
        pickedTrades: picked.contains(trade) ? picked.difference({trade}) : picked.union({trade}),
      ),
    );
  }

  /// Saves the business details, copies the newly picked trades, then signals
  /// [OnboardingSignal.finished].
  Future<void> submit() async {
    if (!state.canSubmit) return;
    // Only the new ones: a copy restores the deleted services of its trade.
    final added = state.pickedTrades.difference(state.ownedTrades);
    await _finish(() async {
      if (state.hasProfile) await _saveDetails();
      if (added.isNotEmpty) await _catalogService.copyDefaults(added);
    });
  }

  /// `CatalogService.ensureDefaults()`, then [OnboardingSignal.finished].
  Future<void> skip() async {
    if (state.isSaving) return;
    await _finish(_catalogService.ensureDefaults);
  }

  /// The three typed values; everything else as the profile is now.
  Future<void> _saveDetails() async {
    final profile = await _profileService.watch().first;
    if (profile == null) throw const ProfileNotFoundException();
    await _profileService.save(
      businessName: state.businessName,
      ownerName: state.ownerName,
      phone: state.phone,
      smsTemplate: profile.smsTemplate,
      reminderOffsetsDays: profile.reminderOffsetsDays,
      workStart: _hourMinute(profile.workStart),
      workEnd: _hourMinute(profile.workEnd),
      slotsPerDay: profile.slotsPerDay,
      slotMinutes: profile.slotMinutes,
      travelSpeedKmh: profile.travelSpeedKmh,
      home: PlannerSettings.fromProfile(profile).home,
    );
  }

  /// [state] stays saving after success: the page is leaving.
  Future<void> _finish(Future<void> Function() save) async {
    emit(state.copyWith(isSaving: true));
    try {
      await save();
      if (isClosed) return;
      emitSignal(OnboardingSignal.finished);
    } on Exception catch (error) {
      if (isClosed) return;
      // Only the phone has a field to show its verdict under.
      if (error case ProfileValidationException(error: ProfileValidationError.phoneInvalid)) {
        emit(
          state.copyWith(
            isSaving: false,
            error: const Optional(ProfileValidationError.phoneInvalid),
          ),
        );
        return;
      }
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
    }
  }

  /// `08:00:00` → `08:00`.
  static String _hourMinute(String time) => time.length >= 5 ? time.substring(0, 5) : time;
}
