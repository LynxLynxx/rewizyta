import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Tydzień: a card per day of the strip; a tap opens that day in Dzień.
class const TodayWeekView({
  super.key,
  required final Widget toggle,
  required final VoidCallback onSelect,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<TodayCubit, int>((cubit) => cubit.state.days.length);
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      itemCount: count + 1,
      itemBuilder: (context, index) =>
          index == 0 ? toggle : _WeekCard(index: index - 1, onSelect: onSelect),
    );
  }
}

class const _WeekCard({
  required final int index,
  required final VoidCallback onSelect,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final day = context.select<TodayCubit, TodayDayViewModel?>(
      (cubit) => cubit.state.days.elementAtOrNull(index),
    );
    if (day == null) return const SizedBox.shrink();
    return _CardContent(
      day: day,
      onTap: () {
        context.read<TodayCubit>().selectDay(index);
        onSelect();
      },
    );
  }
}

/// "wt 25.11 … 2 wiz. · 7,4 km" (today's header highlighted), then time and
/// "name · town" per stop.
class const _CardContent({
  required final TodayDayViewModel day,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.textTheme.bodyMedium?.copyWith(
      color: context.colorScheme.onSurfaceVariant,
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: day.isToday ? context.appColors.selectedBackground : null,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${day.weekday(l10n)} ${day.dayMonth}',
                        style: context.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    // Wraps at large text rather than push the date off.
                    Flexible(
                      child: Text(day.weekSummary(l10n), style: muted, textAlign: TextAlign.end),
                    ),
                  ],
                ),
              ),
            ),
            for (final stop in day.stops)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 50),
                      child: Text(
                        formatTime(stop.startsAt),
                        style: muted?.copyWith(fontFamily: AppFonts.mono),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        [stop.name, ?stop.town].join(' · '),
                        style: context.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
