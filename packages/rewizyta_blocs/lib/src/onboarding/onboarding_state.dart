import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// The first run's steps, in order.
enum OnboardingStep() {
  profile,
  source,
}

/// Where the technician takes the first clients from.
enum OnboardingSource() {
  contacts,
  manual,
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
  final OnboardingStep step = OnboardingStep.profile,
  final OnboardingSource source = OnboardingSource.contacts,
}) with Equatable {
  bool get canSubmit =>
      !isLoading &&
      !tradesFailed &&
      !isSaving &&
      (ownedTrades.isNotEmpty || pickedTrades.isNotEmpty);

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
    OnboardingStep? step,
    OnboardingSource? source,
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
    step: step ?? this.step,
    source: source ?? this.source,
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
    step,
    source,
  ];
}

enum OnboardingSignal() {
  /// Skipped, with the catalogue in place; the page opens the Today tab.
  finished,
}
