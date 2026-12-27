import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rewizyta_blocs/src/common/bloc_error_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/common/bloc_signal_emitter_mixin.dart';
import 'package:rewizyta_blocs/src/onboarding/onboarding_state.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Pierwsze uruchomienie: the trades whose default services the catalogue
/// gets. It only adds; removing belongs to Usługi i cykle.
class OnboardingCubit(final CatalogService _catalogService)
    extends Cubit<OnboardingState>
    with
        BlocErrorEmitterMixin<OnboardingState>,
        BlocSignalEmitterMixin<OnboardingSignal, OnboardingState> {
  this : super(const OnboardingState());

  /// Reads the trades the user already has, once.
  Future<void> init() async {
    try {
      final trades = await _catalogService.watchTrades().first;
      if (isClosed) return;
      emit(
        state.copyWith(
          isLoading: false,
          ownedTrades: {for (final trade in trades) ?trade.template},
        ),
      );
    } on Exception catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isLoading: false));
      emitError(LocalizedException.create(error));
    }
  }

  /// Ignored for an owned trade and while saving.
  void toggleTrade(TradeTemplate trade) {
    if (state.isSaving || state.ownedTrades.contains(trade)) return;
    final picked = state.pickedTrades;
    emit(
      state.copyWith(
        pickedTrades: picked.contains(trade) ? picked.difference({trade}) : picked.union({trade}),
      ),
    );
  }

  /// Copies the newly picked trades, then signals [OnboardingSignal.finished].
  Future<void> submit() async {
    if (!state.canSubmit) return;
    // Only the new ones: a copy restores the deleted services of its trade.
    final added = state.pickedTrades.difference(state.ownedTrades);
    await _finish(() async {
      if (added.isNotEmpty) await _catalogService.copyDefaults(added);
    });
  }

  /// `CatalogService.ensureDefaults()`, then [OnboardingSignal.finished].
  Future<void> skip() async {
    if (state.isSaving) return;
    await _finish(_catalogService.ensureDefaults);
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
      emit(state.copyWith(isSaving: false));
      emitError(LocalizedException.create(error));
    }
  }
}
