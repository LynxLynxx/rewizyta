import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A chip per default trade; several can be picked, an owned one stays on.
class const OnboardingTradeChips({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (owned, picked, failed) = context
        .select<OnboardingCubit, (Set<TradeTemplate>, Set<TradeTemplate>, bool)>(
          (cubit) => (
            cubit.state.ownedTrades,
            cubit.state.pickedTrades,
            cubit.state.tradesFailed,
          ),
        );
    return _TradeChips(
      owned: owned,
      picked: picked,
      onToggle: failed ? null : (trade) => context.read<OnboardingCubit>().toggleTrade(trade),
    );
  }
}

class const _TradeChips({
  required final Set<TradeTemplate> owned,
  required final Set<TradeTemplate> picked,
  required final ValueChanged<TradeTemplate>? onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final trade in TradeTemplate.values)
          _TradeChip(
            label: trade.localizedName(context.l10n),
            selected: owned.contains(trade) || picked.contains(trade),
            onSelected: owned.contains(trade) || onToggle == null ? null : (_) => onToggle!(trade),
          ),
      ],
    );
  }
}

class const _TradeChip({
  required final String label,
  required final bool selected,
  required final ValueChanged<bool>? onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // RawChip stays enabled without onSelected; a FilterChip would fade the label.
    return RawChip(
      // A minimum, not a height, so large text still fits: 48 with the padding.
      label: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Align(widthFactor: 1, heightFactor: 1, child: Text(label)),
      ),
      padding: const EdgeInsets.all(AppSpacing.sm),
      labelStyle: selected ? const TextStyle(fontWeight: FontWeight.w600) : null,
      side: BorderSide(
        color: selected ? context.colorScheme.primary : context.colorScheme.outlineVariant,
      ),
      selected: selected,
      onSelected: onSelected,
    );
  }
}
