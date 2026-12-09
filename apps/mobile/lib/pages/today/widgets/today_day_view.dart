import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/today/widgets/today_empty.dart';
import 'package:rewizyta/pages/today/widgets/today_next_stop_card.dart';
import 'package:rewizyta/pages/today/widgets/today_overdue_banner.dart';
import 'package:rewizyta/pages/today/widgets/today_stop_row.dart';
import 'package:rewizyta/pages/today/widgets/today_strip.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The selected day: header, stops in route order (the next stop as the
/// card), then "Ułóż trasę" or the empty state.
class const TodayDayView({super.key, required final Widget toggle}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final day = context.select<TodayCubit, TodayDayViewModel?>(
      (cubit) => cubit.state.days.elementAtOrNull(cubit.state.selected),
    );
    if (day == null) return const SizedBox.shrink();
    // The rows get callbacks bound here: a dragged row is drawn in the
    // overlay, above the provider, so its own context can't read the cubit.
    return _DayList(
      day: day,
      toggle: toggle,
      onOpen: (clientId) {
        final cubit = context.read<TodayCubit>();
        openClientCard(context, clientId, onUndo: () => cubit.restoreClient(clientId));
      },
      onNoShow: (appointmentId) => context.read<TodayCubit>().markNoShow(appointmentId),
      onReorder: (from, to) =>
          context.read<TodayCubit>().moveStop(day.stops[from].appointmentId, to),
      onOptimise: () => context.read<TodayCubit>().optimise(),
    );
  }
}

class const _DayList({
  required final TodayDayViewModel day,
  required final Widget toggle,
  required final ValueChanged<String> onOpen,
  required final ValueChanged<String> onNoShow,
  required final ReorderCallback onReorder,
  required final VoidCallback onOptimise,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final next = day.nextStop;
    // A long press picks a stop up, so a swipe anywhere scrolls. Not Flutter's
    // default listener over the whole item: on the next-stop card a slow press
    // on a button must still act. Screen readers get the list's move actions.
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      onReorderItem: onReorder,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      header: _DayHeader(day: day, toggle: toggle),
      footer: day.stops.isEmpty
          ? TodayEmpty(title: l10n.todayEmpty, text: l10n.todayEmptyHint)
          : day.canOptimise
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: OutlinedButton(
                onPressed: onOptimise,
                child: Text(day.optimiseLabel(l10n)),
              ),
            )
          : null,
      itemCount: day.stops.length,
      itemBuilder: (context, index) {
        final stop = day.stops[index];
        final key = ValueKey(stop.appointmentId);
        return stop.appointmentId == next?.appointmentId
            ? TodayNextStopCard(
                key: key,
                index: index,
                stop: stop,
                onOpen: () => onOpen(stop.clientId),
                onNoShow: () => onNoShow(stop.appointmentId),
              )
            : ReorderableDelayedDragStartListener(
                key: key,
                index: index,
                child: TodayStopRow(stop: stop, onOpen: () => onOpen(stop.clientId)),
              );
      },
    );
  }
}

/// "25.11 · 4 wizyty", the toggle, the strip, the banner and "all done".
class const _DayHeader({
  required final TodayDayViewModel day,
  required final Widget toggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            day.subtitle(l10n),
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        toggle,
        const TodayStrip(),
        const TodayOverdueBanner(),
        if (day.isAllDone)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(l10n.todayAllDone, style: context.textTheme.bodyLarge),
          ),
      ],
    );
  }
}
