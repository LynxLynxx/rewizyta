import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

enum TodayViewMode() {
  day,
  week,
}

/// "Dzień | Tydzień", at the top of either view.
class const TodayViewToggle({
  super.key,
  required final TodayViewMode view,
  required final ValueChanged<TodayViewMode> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
      child: SegmentedButton<TodayViewMode>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: TodayViewMode.day, label: Text(l10n.todayDayView)),
          ButtonSegment(value: TodayViewMode.week, label: Text(l10n.todayWeekView)),
        ],
        selected: {view},
        onSelectionChanged: (selection) => onChanged(selection.single),
      ),
    );
  }
}
