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
/// business details, when the phone has a profile, redeems a promo code, asks
/// for what the caller card needs and whether usage statistics may be sent.
class OnboardingCubit(
  final CatalogService _catalogService,
  final ProfileService _profileService,
  final AccountService _accountService,
  final CallerCardRoleService _callerCardRoleService,
  final ContactsService _contactsService,
  final AnalyticsConsentService _consentService,
) extends Cubit<OnboardingState>
    with
        BlocErrorEmitterMixin<OnboardingState>,
        BlocSignalEmitterMixin<OnboardingSignal, OnboardingState> {
  this : super(const OnboardingState());

  /// The business details as loaded or last saved.
  (String, String, String)? _savedDetails;

  (String, String, String) get _typedDetails => (state.businessName, state.ownerName, state.phone);

  /// Reads the trades the user already has, what the phone allows the caller
  /// card, the profile and whether analytics is unanswered, once. All of it is
  /// in before loading ends, so the number of steps stays.
  Future<void> init() async {
    Set<TradeTemplate>? owned;
    Exception? tradesError;
    try {
      owned = await _readOwnedTrades();
    } on Exception catch (error) {
      tradesError = error;
    }
    if (isClosed) return;
    final access = await _callerCardRoleService.access();
    if (isClosed) return;
    if (tradesError != null) {
      emit(
        state.copyWith(
          isLoading: false,
          pickedTrades: const {},
          tradesFailed: true,
          callerCardAccess: access,
          asksAnalytics: _isUnanswered,
        ),
      );
      emitError(LocalizedException.create(tradesError));
      return;
    }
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
        callerCardAccess: access,
        asksAnalytics: _isUnanswered,
      ),
    );
    _savedDetails = _typedDetails;
  }

  bool get _isUnanswered => _consentService.consent == AnalyticsConsent.undecided;

  Future<Set<TradeTemplate>> _readOwnedTrades() async {
    final trades = await _catalogService.watchTrades().first;
    return {for (final trade in trades) ?trade.template};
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

  /// `CatalogService.ensureDefaults()`, then the question about analytics or,
  /// when it is not asked, [OnboardingSignal.finished]. [state] stays saving
  /// after that signal: the page is leaving. Ignored while loading, before it is
  /// known whether to ask, and while saving.
  Future<void> skip() async {
    if (state.isLoading || state.isSaving) return;
    if (!await _save(_catalogService.ensureDefaults)) return;
    if (!state.asksAnalytics) {
      emitSignal(OnboardingSignal.finished);
      return;
    }
    // Back returns to the profile, which shows what was just stored as owned.
    // A failed read must not keep the user from the question.
    Set<TradeTemplate>? owned;
    try {
      owned = await _readOwnedTrades();
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
    if (isClosed) return;
    emit(
      state.copyWith(
        isSaving: false,
        ownedTrades: owned,
        tradesFailed: owned == null,
        step: OnboardingStep.analytics,
        askedAfterSkip: true,
      ),
    );
  }

  /// Stores the answer, then leaves the question. Ignored while a call runs.
  Future<void> answerAnalytics({required bool granted}) async {
    if (state.step != OnboardingStep.analytics || state.isSaving) return;
    if (!await _save(() => _consentService.setGranted(granted: granted))) return;
    if (state.askedAfterSkip) {
      emitSignal(OnboardingSignal.finished);
      return;
    }
    emit(state.copyWith(isSaving: false, step: _stepBy(1)));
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

  /// Asks for the call-screening role and, once it is given, for the contacts.
  /// Asked again with the role held, a refusal without a dialog opens the app's
  /// settings. Ignored while a call or a dialog is open.
  Future<void> requestCallerCard() async {
    if (state.isSaving) return;
    final asksAgain = state.callerCardAccess == CallerCardAccess.withoutContacts;
    emit(state.copyWith(isSaving: true));
    CallerCardAccess? access;
    try {
      access = await _callerCardRoleService.request();
      if (isClosed) return;
      if (access == CallerCardAccess.withoutContacts) {
        if (asksAgain) {
          final permission = await _contactsService.requestPermissionAgain();
          if (isClosed) return;
          if (permission == ContactsPermission.blocked) {
            await _contactsService.openPermissionSettings();
          }
        } else {
          await _contactsService.requestPermission();
        }
        if (isClosed) return;
        final after = await _callerCardRoleService.access();
        if (after != CallerCardAccess.unsupported) access = after;
      }
    } on Exception catch (error) {
      if (isClosed) return;
      emitError(LocalizedException.create(error));
    }
    if (isClosed) return;
    emit(_withCallerCard(access, isRequest: true).copyWith(isSaving: false));
  }

  /// Reads the access again, after the phone's settings. Ignored while a dialog
  /// is open, which resumes the app as it closes, and on a phone without the step.
  Future<void> refreshCallerCard() async {
    if (state.isSaving || state.callerCardAccess == CallerCardAccess.unsupported) return;
    final access = await _callerCardRoleService.access();
    if (isClosed || state.isSaving) return;
    emit(_withCallerCard(access));
  }

  Future<void> openCallerCardSettings() => _callerCardRoleService.openSettings();

  /// [state] after reading [read]. `unsupported` after loading is a failed read:
  /// the access stays, so the current step is never dropped. A request that
  /// leaves the role missing is a refusal.
  OnboardingState _withCallerCard(CallerCardAccess? read, {bool isRequest = false}) {
    if (read == null) return state;
    final access = read == CallerCardAccess.unsupported ? state.callerCardAccess : read;
    return state.copyWith(
      callerCardAccess: access,
      callerCardRefused: isRequest && access == CallerCardAccess.off ? true : null,
    );
  }

  /// Leaves the step as it is; after a skip, the question leaves the screen.
  /// Ignored while a call runs.
  void next() {
    if (state.askedAfterSkip) {
      if (state.isSaving) return;
      // Saving, so that a second tap does not finish twice.
      emit(state.copyWith(isSaving: true));
      emitSignal(OnboardingSignal.finished);
      return;
    }
    _move(1);
  }

  /// Ignored while a call runs.
  void back() {
    if (state.askedAfterSkip) {
      if (state.isSaving) return;
      emit(state.copyWith(step: OnboardingStep.profile, askedAfterSkip: false));
      return;
    }
    _move(-1);
  }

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
