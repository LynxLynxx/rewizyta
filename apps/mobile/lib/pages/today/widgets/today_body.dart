import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/today/widgets/today_day_view.dart';
import 'package:rewizyta/pages/today/widgets/today_empty.dart';
import 'package:rewizyta/pages/today/widgets/today_view_toggle.dart';
import 'package:rewizyta/pages/today/widgets/today_week_view.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The spinner, why there is no plan, or Dzień / Tydzień.
class const TodayBody({super.key}) extends StatefulWidget {
  @override
  State<TodayBody> createState() => _TodayBodyState();
}

class _TodayBodyState() extends State<TodayBody> {
  /// Dzień / Tydzień: view chrome, not cubit state.
  var _view = TodayViewMode.day;

  void _show(TodayViewMode view) => setState(() => _view = view);

  @override
  Widget build(BuildContext context) {
    final (isLoading, hasDays) = context.select<TodayCubit, (bool, bool)>(
      (cubit) => (cubit.state.isLoading, cubit.state.days.isNotEmpty),
    );
    if (isLoading) return const Center(child: CircularProgressIndicator());
    // A stream failed before the first week arrived; the toast says why.
    if (!hasDays) return TodayEmpty(text: context.l10n.todayLoadFailed);
    // Built here, so a change of day never rebuilds it.
    final toggle = TodayViewToggle(view: _view, onChanged: _show);
    return switch (_view) {
      TodayViewMode.day => TodayDayView(toggle: toggle),
      TodayViewMode.week => TodayWeekView(
        toggle: toggle,
        onSelect: () => _show(TodayViewMode.day),
      ),
    };
  }
}
