import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Today and the next six days. Scrolls sideways, so it survives 200% text.
class const TodayStrip({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<TodayCubit, int>((cubit) => cubit.state.days.length);
    return ChipStrip(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      prototypeLabel: const _ChipLabel(weekday: ' ', date: ' ', hasVisits: false),
      itemCount: count,
      itemBuilder: (context, index) => _StripChip(index: index),
    );
  }
}

class const _StripChip({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (day, selected) = context.select<TodayCubit, (TodayDayViewModel?, bool)>(
      (cubit) => (cubit.state.days.elementAtOrNull(index), index == cubit.state.selected),
    );
    if (day == null) return const SizedBox.shrink();
    return _DayChip(
      day: day,
      selected: selected,
      onSelected: () => context.read<TodayCubit>().selectDay(index),
    );
  }
}

class const _DayChip({
  required final TodayDayViewModel day,
  required final bool selected,
  required final VoidCallback onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ChoiceChip(
      selected: selected,
      onSelected: (_) => onSelected(),
      // The chip adds the button and selected state; the label replaces
      // "wt / 25" for screen readers and Maestro.
      label: Semantics(
        label: day.stripLabel(l10n),
        excludeSemantics: true,
        child: _ChipLabel(
          weekday: day.weekday(l10n),
          date: '${day.day.day}',
          hasVisits: day.stops.isNotEmpty,
        ),
      ),
    );
  }
}

/// "wt / 25 / dot". With blank texts it also gives the strip its height.
class const _ChipLabel({
  required final String weekday,
  required final String date,
  required final bool hasVisits,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(weekday, style: context.textTheme.labelMedium),
        Text(date, style: context.textTheme.titleMedium?.copyWith(fontFamily: AppFonts.mono)),
        const SizedBox(height: AppSpacing.xs),
        // The dot: the day has visits.
        SizedBox.square(
          dimension: 6,
          child: hasVisits
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.appColors.accent,
                    shape: BoxShape.circle,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}
