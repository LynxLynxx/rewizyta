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
/// business details, when the phone has a profile, and redeems a promo code.
class OnboardingCubit(
  final CatalogService _catalogService,
  final ProfileService _profileService,
  final AccountService _accountService,
) extends Cubit<OnboardingState>
    with
        BlocErrorEmitterMixin<OnboardingState>,
        BlocSignalEmitterMixin<OnboardingSignal, OnboardingState> {
  this : super(const OnboardingState());

  /// The business details as loaded or last saved.
  (String, String, String)? _savedDetails;

  (String, String, String) get _typedDetails => (state.businessName, state.ownerName, state.phone);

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
    _savedDetails = _typedDetails;
  }

  void update({String? businessName, String? ownerName, String? phone, String? promoCode}) {
    emit(
      state.copyWith(
        businessName: businessName,
        ownerName: ownerName,
        phone: phone,
        error: const Optional.empty(),
        promoCode: promoCode,
        // Only an edit of the code takes its refusal away.
        promo: promoCode != null && state.promo is PromoRefused ? const PromoTyping() : null,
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

  /// Saves the business details, copies the newly picked trades, then moves to
  /// the next step with them owned.
  Future<void> submit() async {
    if (!state.canSubmit) return;
    // Only the new ones: a copy restores the deleted services of its trade.
    final added = state.pickedTrades.difference(state.ownedTrades);
    final saved = await _save(() async {
      if (state.hasProfile) await _saveDetails();
      if (added.isNotEmpty) await _catalogService.copyDefaults(added);
    });
    if (!saved) return;
    emit(
      state.copyWith(
        isSaving: false,
        ownedTrades: state.ownedTrades.union(added),
        pickedTrades: const {},
        step: _stepBy(1),
      ),
    );
  }

  /// `CatalogService.ensureDefaults()`, then [OnboardingSignal.finished].
  /// [state] stays saving after success: the page is leaving.
  Future<void> skip() async {
    if (state.isSaving) return;
    if (await _save(_catalogService.ensureDefaults)) emitSignal(OnboardingSignal.finished);
  }

  void selectSource(OnboardingSource source) => emit(state.copyWith(source: source));

  /// Sends the code once: ignored while a call runs and after a success.
  Future<void> redeem() async {
    if (state.step != OnboardingStep.promo || !state.canRedeem) return;
    final code = state.promoCode;
    late final DateTime paidUntil;
    final redeemed = await _save(() async {
      paidUntil = await _accountService.redeemPromo(code);
    });
    if (!redeemed) return;
    emit(state.copyWith(isSaving: false, promo: PromoRedeemed(paidUntil)));
  }

  /// Leaves the step as it is. Ignored while a call runs.
  void next() => _move(1);

  /// Ignored while a call runs.
  void back() => _move(-1);

  void _move(int offset) {
    if (state.isSaving) return;
    emit(state.copyWith(step: _stepBy(offset)));
  }

  /// The step [offset] places from the current one, staying inside the list.
  OnboardingStep _stepBy(int offset) {
    final steps = state.steps;
    return steps[(steps.indexOf(state.step) + offset).clamp(0, steps.length - 1)];
  }

  /// The three typed values; everything else as the profile is now. Nothing is
  /// written, or uploaded, when they were not changed.
  Future<void> _saveDetails() async {
    final details = _typedDetails;
    if (details == _savedDetails) return;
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
    _savedDetails = details;
  }

  /// True when [save] went through and the cubit is still open; [state] is then
  /// still saving. A failure ends the saving and is said here.
  Future<bool> _save(Future<void> Function() save) async {
    emit(state.copyWith(isSaving: true));
    try {
      await save();
      return !isClosed;
    } on Exception catch (error) {
      if (isClosed) return false;
      if (error case PromoRefusedException(:final refusal)) {
        emit(state.copyWith(isSaving: false, promo: PromoRefused(refusal)));
        return false;
      }
      // Of the profile's verdicts only the phone's has a field to sit under.
      if (error case ProfileValidationException(error: ProfileValidationError.phoneInvalid)) {
        emit(
          state.copyWith(
            isSaving: false,
            error: const Optional(ProfileValidationError.phoneInvalid),
          ),
        );
        return false;
      }
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
      return false;
    }
  }

  /// `08:00:00` → `08:00`.
  static String _hourMinute(String time) => time.length >= 5 ? time.substring(0, 5) : time;
}
