import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

const _tallestBar = 76.0;
const _shortestBar = 4.0;

/// "WIZYTY W TYGODNIACH": a bar per week, the current one in the accent colour.
class const MonthWeeksCard({super.key, required final List<MonthWeekViewModel> weeks})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final most = weeks.fold(1, (most, week) => math.max(most, week.visits));
    final muted = context.colorScheme.onSurfaceVariant;
    final mono = context.textTheme.bodySmall?.copyWith(fontFamily: AppFonts.mono);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Text(
              context.l10n.monthWeeks.toUpperCase(),
              style: context.textTheme.labelMedium?.copyWith(color: muted),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 10,
              children: [
                for (final week in weeks)
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: AppSpacing.xs,
                      children: [
                        Text('${week.visits}', style: mono),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: week.isCurrent
                                ? context.appColors.accent
                                : context.colorScheme.onSurface,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            height: math.max(_shortestBar, week.visits / most * _tallestBar),
                          ),
                        ),
                        Text(week.label, style: mono?.copyWith(color: muted, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
