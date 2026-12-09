import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The two cards under the switcher: the visits and the change on the month
/// before, the revenue and the average.
class const MonthStats({super.key, required final MonthSummaryViewModel summary})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final average = summary.averageGrosze;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Expanded(
          child: _StatCard(
            label: l10n.monthVisits,
            value: '${summary.visits}',
            note: summary.delta(l10n),
          ),
        ),
        Expanded(
          child: _StatCard(
            label: l10n.monthRevenue,
            value: l10n.visitPriceAmount(formatMoney(summary.totalGrosze)),
            note: average == null ? l10n.monthNoPrices : l10n.monthAverage(formatMoney(average)),
          ),
        ),
      ],
    );
  }
}

class const _StatCard({
  required final String label,
  required final String value,
  required final String note,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final muted = context.colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(label.toUpperCase(), style: context.textTheme.labelMedium?.copyWith(color: muted)),
            Text(
              value,
              style: context.textTheme.headlineMedium?.copyWith(
                fontFamily: AppFonts.mono,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
            Text(note, style: context.textTheme.bodySmall?.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}
