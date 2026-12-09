import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "‹ Wrzesień 2026 ›": the month shown and the arrows to its neighbours.
class const MonthSwitcher({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (month, canGoPrevious, canGoNext) = context
        .select<MonthSummaryCubit, (DateTime?, bool, bool)>(
          (cubit) => (cubit.state.summary?.month, cubit.state.canGoPrevious, cubit.state.canGoNext),
        );
    if (month == null) return const SizedBox.shrink();
    return _MonthSwitcher(
      label: formatMonth(context.l10n, month),
      onPrevious: canGoPrevious ? () => context.read<MonthSummaryCubit>().previous() : null,
      onNext: canGoNext ? () => context.read<MonthSummaryCubit>().next() : null,
    );
  }
}

class const _MonthSwitcher({
  required final String label,
  required final VoidCallback? onPrevious,
  required final VoidCallback? onNext,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _Arrow(text: '‹', tooltip: l10n.monthPrevious, onPressed: onPrevious),
        Flexible(
          child: Text(label, style: context.textTheme.titleLarge, textAlign: TextAlign.center),
        ),
        _Arrow(text: '›', tooltip: l10n.monthNext, onPressed: onNext),
      ],
    );
  }
}

class const _Arrow({
  required final String text,
  required final String tooltip,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton(
        // The theme stretches buttons to full width; a round one cannot.
        style: OutlinedButton.styleFrom(
          shape: const CircleBorder(),
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
        ),
        onPressed: onPressed,
        child: Text(text, style: context.textTheme.titleLarge),
      ),
    );
  }
}
