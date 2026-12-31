import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// The first run's steps, in order.
enum OnboardingStep() {
  profile,

  /// The promo code from the waitlist; only with a profile.
  promo,

  /// The caller card; only on a phone that can show it.
  callerCard,

  /// The question about usage statistics; only while it is unanswered.
  analytics,

  /// Last: it leaves the screen.
  source,
}

/// Where the technician takes the first clients from.
enum OnboardingSource() {
  contacts,
  manual,
}

/// What became of the typed promo code.
sealed class const PromoOutcome() with Equatable {
  @override
  List<Object?> get props => [];
}

/// Nothing to say: not sent yet, or edited since the refusal.
final class const PromoTyping() extends PromoOutcome;

final class const PromoRefused(final PromoRefusal refusal) extends PromoOutcome {
  @override
  List<Object?> get props => [refusal];
}

final class const PromoRedeemed(
  /// As the server gave it: the UTC day until which reminders are paid.
  final DateTime paidUntil,
) extends PromoOutcome {
  @override
  List<Object?> get props => [paidUntil];
}

/// The first-run screen: which default trades the user has and picks, the
/// business details reminder texts use, and where the clients come from.
final class const OnboardingState({
  final bool isLoading = true,
  final bool isSaving = false,

  /// Defaults the user already has: shown selected, never removed here.
  final Set<TradeTemplate> ownedTrades = const {},
  final Set<TradeTemplate> pickedTrades = const {},

  /// The owned trades could not be read: nothing can be picked or started,
  /// since a copy would restore deleted default services.
  final bool tradesFailed = false,

  /// False without a profile on the phone: the fields are left out.
  final bool hasProfile = false,
  final String businessName = '',
  final String ownerName = '',
  final String phone = '',

  /// The service's verdict on the last save; cleared by the next edit.
  final ProfileValidationError? error,
  final String promoCode = '',
  final PromoOutcome promo = const PromoTyping(),
  final OnboardingStep step = OnboardingStep.profile,
  final OnboardingSource source = OnboardingSource.contacts,
  final CallerCardAccess callerCardAccess = CallerCardAccess.unsupported,

  /// The last request for the role was turned down.
  final bool callerCardRefused = false,

  /// The account had not answered about analytics on this phone when the screen
  /// opened. Read once: an answer must not take the step away or change the
  /// counts. An account restored on another phone has no first run, so it is
  /// not asked by itself, only when the user opens this screen from More; the
  /// switch on the Account screen is its other way to agree.
  final bool asksAnalytics = false,

  /// The question was opened by skipping the profile step: leaving it leaves
  /// the screen, and back returns to the profile.
  final bool askedAfterSkip = false,
}) with Equatable {
  bool get canSubmit =>
      !isLoading &&
      !tradesFailed &&
      !isSaving &&
      (ownedTrades.isNotEmpty || pickedTrades.isNotEmpty);

  /// The steps of this phone, in order. Without a profile there is no account
  /// to give a promo code's time to.
  List<OnboardingStep> get steps => [
    OnboardingStep.profile,
    if (hasProfile) OnboardingStep.promo,
    if (callerCardAccess != CallerCardAccess.unsupported) OnboardingStep.callerCard,
    if (asksAnalytics) OnboardingStep.analytics,
    OnboardingStep.source,
  ];

  bool get canRedeem => !isSaving && promo is! PromoRedeemed && promoCode.trim().isNotEmpty;

  OnboardingState copyWith({
    bool? isLoading,
    bool? isSaving,
    Set<TradeTemplate>? ownedTrades,
    Set<TradeTemplate>? pickedTrades,
    bool? tradesFailed,
    bool? hasProfile,
    String? businessName,
    String? ownerName,
    String? phone,
    Optional<ProfileValidationError>? error,
    String? promoCode,
    PromoOutcome? promo,
    OnboardingStep? step,
    OnboardingSource? source,
    CallerCardAccess? callerCardAccess,
    bool? callerCardRefused,
    bool? asksAnalytics,
    bool? askedAfterSkip,
  }) => OnboardingState(
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    ownedTrades: ownedTrades ?? this.ownedTrades,
    pickedTrades: pickedTrades ?? this.pickedTrades,
    tradesFailed: tradesFailed ?? this.tradesFailed,
    hasProfile: hasProfile ?? this.hasProfile,
    businessName: businessName ?? this.businessName,
    ownerName: ownerName ?? this.ownerName,
    phone: phone ?? this.phone,
    error: error.dataOr(this.error),
    promoCode: promoCode ?? this.promoCode,
    promo: promo ?? this.promo,
    step: step ?? this.step,
    source: source ?? this.source,
    callerCardAccess: callerCardAccess ?? this.callerCardAccess,
    // Only a role that is still missing stays refused.
    callerCardRefused:
        (callerCardAccess ?? this.callerCardAccess) == CallerCardAccess.off &&
        (callerCardRefused ?? this.callerCardRefused),
    asksAnalytics: asksAnalytics ?? this.asksAnalytics,
    askedAfterSkip: askedAfterSkip ?? this.askedAfterSkip,
  );

  @override
  List<Object?> get props => [
    isLoading,
    isSaving,
    ownedTrades,
    pickedTrades,
    tradesFailed,
    hasProfile,
    businessName,
    ownerName,
    phone,
    error,
    promoCode,
    promo,
    step,
    source,
    callerCardAccess,
    callerCardRefused,
    asksAnalytics,
    askedAfterSkip,
  ];

  /// Without the code and the typed details: AppBlocObserver logs every state.
  @override
  String toString() =>
      'OnboardingState(step: $step, isLoading: $isLoading, isSaving: $isSaving, promo: $promo)';
}

enum OnboardingSignal() {
  /// Skipped, with the catalogue in place and the question, if asked, left; the
  /// page opens the Today tab.
  finished,
}
