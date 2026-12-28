import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// The first-run screen: which default trades the user has and picks, and the
/// business details reminder texts use.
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
  ];
}

enum OnboardingSignal() {
  /// The catalogue is in place; the page opens Dziś.
  finished,
}
