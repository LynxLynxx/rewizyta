import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// The first-run screen: which default trades the user has and picks.
final class const OnboardingState({
  final bool isLoading = true,
  final bool isSaving = false,

  /// Defaults the user already has: shown selected, never removed here.
  final Set<TradeTemplate> ownedTrades = const {},
  final Set<TradeTemplate> pickedTrades = const {},
}) with Equatable {
  bool get canSubmit =>
      !isLoading && !isSaving && (ownedTrades.isNotEmpty || pickedTrades.isNotEmpty);

  OnboardingState copyWith({
    bool? isLoading,
    bool? isSaving,
    Set<TradeTemplate>? ownedTrades,
    Set<TradeTemplate>? pickedTrades,
  }) => OnboardingState(
    isLoading: isLoading ?? this.isLoading,
    isSaving: isSaving ?? this.isSaving,
    ownedTrades: ownedTrades ?? this.ownedTrades,
    pickedTrades: pickedTrades ?? this.pickedTrades,
  );

  @override
  List<Object?> get props => [isLoading, isSaving, ownedTrades, pickedTrades];
}

enum OnboardingSignal() {
  /// The catalogue is in place; the page opens Dziś.
  finished,
}
