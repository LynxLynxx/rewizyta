import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/theme/app_colors.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Dziś: the start screen, the selected day's stops in route order.
class const TodayPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<TodayCubit>()..init(),
      child: const TodayView(),
    );
  }
}

@visibleForTesting
class const TodayView({super.key}) extends StatefulWidget {
  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState()
    extends State<TodayView>
    with
        ErrorHandlerStateMixin<TodayCubit, TodayView>,
        SignalHandlerStateMixin<TodayCubit, TodaySignal, TodayView> {
  /// Back from the background after midnight, Dziś moves to the new today.
  late final AppLifecycleListener _lifecycle;

  /// Dzień / Tydzień: view chrome, not cubit state.
  var _view = _View.day;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: context.read<TodayCubit>().refreshDay);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void handleSignal(TodaySignal signal) {
    final l10n = context.l10n;
    final cubit = context.read<TodayCubit>();
    ScaffoldMessenger.of(context).showSnackBar(switch (signal) {
      RouteOptimised() => SnackBar(content: Text(l10n.todayRouteOptimised)),
      NoShowMarked(:final appointmentId) => SnackBar(
        content: Text(l10n.todayNoShowMarked),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => cubit.undoNoShow(appointmentId),
        ),
      ),
    });
  }

  Future<void> _openClient(String id) {
    final cubit = context.read<TodayCubit>();
    return openClientCard(context, id, onUndo: () => cubit.restoreClient(id));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TodayCubit, TodayState>(
      builder: (context, state) {
        final day = state.days.elementAtOrNull(state.selected);
        final toggle = _ViewToggle(
          view: _view,
          onChanged: (view) => setState(() => _view = view),
        );
        return Scaffold(
          appBar: AppBar(title: Text(context.l10n.todayTitle)),
          body: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : day == null
              // A stream failed before the first week arrived; the toast says why.
              ? _Empty(text: context.l10n.todayLoadFailed)
              : switch (_view) {
                  _View.day => _Day(state: state, day: day, toggle: toggle, onOpen: _openClient),
                  _View.week => _Week(
                    days: state.days,
                    toggle: toggle,
                    onSelect: (index) {
                      context.read<TodayCubit>().selectDay(index);
                      setState(() => _view = _View.day);
                    },
                  ),
                },
        );
      },
    );
  }
}

enum _View() {
  day,
  week,
}

/// "Dzień | Tydzień", at the top of either view.
class const _ViewToggle({
  required final _View view,
  required final ValueChanged<_View> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
      child: SegmentedButton<_View>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: _View.day, label: Text(l10n.todayDayView)),
          ButtonSegment(value: _View.week, label: Text(l10n.todayWeekView)),
        ],
        selected: {view},
        onSelectionChanged: (selection) => onChanged(selection.single),
      ),
    );
  }
}

/// The selected day: header, stops in route order (the next stop as the
/// card), then "Ułóż trasę" or the empty state.
class const _Day({
  required final TodayState state,
  required final TodayDayViewModel day,
  required final Widget toggle,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    TodayCubit cubit() => context.read<TodayCubit>();
    final next = day.nextStop;
    return ReorderableListView(
      // Only the handles start a drag, so a long press on a row does nothing.
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) => cubit().moveStop(day.stops[from].appointmentId, to),
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      header: Column(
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
          _Strip(
            days: state.days,
            selected: state.selected,
            onSelect: (index) => cubit().selectDay(index),
          ),
          if (state.overdueUnbooked > 0) _OverdueBanner(count: state.overdueUnbooked),
          if (day.isAllDone)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(l10n.todayAllDone, style: context.textTheme.bodyLarge),
            ),
        ],
      ),
      footer: day.stops.isEmpty
          ? _Empty(text: l10n.todayEmpty)
          : day.canOptimise
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: OutlinedButton(
                onPressed: () => cubit().optimise(),
                child: Text(day.optimiseLabel(l10n)),
              ),
            )
          : null,
      children: [
        for (final (index, stop) in day.stops.indexed)
          if (stop.appointmentId == next?.appointmentId)
            _NextStopCard(
              key: ValueKey(stop.appointmentId),
              index: index,
              stop: stop,
              onOpen: onOpen,
            )
          else
            _StopRow(key: ValueKey(stop.appointmentId), index: index, stop: stop, onOpen: onOpen),
      ],
    );
  }
}

/// Today and the next six days. Scrolls sideways, so it survives 200% text.
class const _Strip({
  required final List<TodayDayViewModel> days,
  required final int selected,
  required final ValueChanged<int> onSelect,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: [
          for (final (index, day) in days.indexed)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: ChoiceChip(
                selected: index == selected,
                onSelected: (_) => onSelect(index),
                // The chip adds the button and selected state; the label
                // replaces "wt / 25" for screen readers and Maestro.
                label: Semantics(
                  label: day.stripLabel(l10n),
                  excludeSemantics: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(day.weekday(l10n), style: context.textTheme.labelMedium),
                      Text(
                        '${day.day.day}',
                        style: context.textTheme.titleMedium?.copyWith(
                          fontFamily: AppFonts.mono,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      // The dot: the day has visits.
                      SizedBox.square(
                        dimension: 6,
                        child: day.stops.isEmpty
                            ? null
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: context.appColors.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "N klientów po terminie bez umówionej wizyty ›" → Terminy, as of today.
class const _OverdueBanner({required final int count}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.l10n.todayOverdueBanner(count);
    final radius = BorderRadius.circular(AppRadius.control);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
      child: Semantics(
        button: true,
        child: Material(
          color: colors.overdueBackground,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () => const DueRoute().go(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + AppSpacing.xs,
                ),
                // Screen readers hear the words, not the glyph.
                child: Text(
                  '$text ›',
                  semanticsLabel: text,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.overdueForeground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "NASTĘPNA": today's first open stop, with what the technician does next.
class const _NextStopCard({
  super.key,
  required final int index,
  required final TodayStopViewModel stop,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final subtitle = stop.subtitle(l10n);
    final phone = stop.phone;
    final address = stop.address;
    // The theme stretches buttons to full width; in the Wrap they sit side by
    // side and stack only at large text.
    const compact = Size(48, 48);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: context.colorScheme.primary, width: 1.5),
        borderRadius: BorderRadius.circular(AppRadius.cardLarge),
      ),
      clipBehavior: Clip.antiAlias,
      // The handle sits outside the tap target, so touching it never opens Klient.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: InkWell(
              onTap: () => onOpen(stop.clientId),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.todayNextStop.toUpperCase(),
                      style: context.textTheme.labelMedium?.copyWith(
                        color: context.appColors.accentText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatTime(stop.startsAt),
                      style: context.textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                    ),
                    Text(
                      stop.name,
                      style: context.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        if (address != null)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: compact),
                            onPressed: () => DirectionsSheet.show(context, address: address),
                            child: Text(l10n.directions),
                          ),
                        if (phone != null)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: compact),
                            onPressed: () =>
                                launchExternal(context, Uri(scheme: 'tel', path: phone)),
                            child: Text(l10n.clientCall),
                          ),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: compact),
                          onPressed: () => VisitSheet.show(
                            context,
                            clientId: stop.clientId,
                            appointmentId: stop.appointmentId,
                          ),
                          child: Text(l10n.visitRecord),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: compact),
                          onPressed: () =>
                              context.read<TodayCubit>().markNoShow(stop.appointmentId),
                          child: Text(l10n.todayNoShow),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          _DragHandle(index: index),
        ],
      ),
    );
  }
}

/// A stop that is not the card: time, name, "town · service", then a status
/// tag, or on a planned stop the km from the one before.
class const _StopRow({
  super.key,
  required final int index,
  required final TodayStopViewModel stop,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final subtitle = stop.subtitle(l10n);
    final tag = switch (stop.status) {
      TodayStopStatus.done => (l10n.todayDoneTag, colors.doneBackground, colors.doneForeground),
      TodayStopStatus.noShow => (
        l10n.todayNoShowTag,
        colors.laterBackground,
        colors.laterForeground,
      ),
      TodayStopStatus.planned => null,
    };
    final legLabel = stop.legLabel(l10n);
    final trailing = switch (tag) {
      (final text, final background, final foreground) => DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.tag),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
          child: Text(
            text,
            style: context.textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      null when legLabel != null => Text(
        legLabel,
        // Words, not the tildes.
        semanticsLabel: stop.legSpokenLabel(l10n),
        style: context.textTheme.labelMedium?.copyWith(
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
      null => null,
    };
    // At large text the time and a trailing tag or km leave the name no room,
    // so they move under the text lines.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colorScheme.outlineVariant)),
      ),
      // The handle sits outside the tap target, so touching it never opens Klient.
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => onOpen(stop.clientId),
              child: ConstrainedBox(
                // A minimum, so the row grows with large text.
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 50),
                        child: Text(
                          formatTime(stop.startsAt),
                          style: context.textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stop.name,
                              style: context.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (subtitle != null)
                              Text(
                                subtitle,
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (trailing != null && stacked) ...[
                              const SizedBox(height: AppSpacing.xs),
                              trailing,
                            ],
                          ],
                        ),
                      ),
                      if (trailing != null && !stacked) ...[
                        const SizedBox(width: AppSpacing.sm),
                        trailing,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          _DragHandle(index: index),
        ],
      ),
    );
  }
}

/// Starts a drag on touch, with no long press. Screen readers reorder through
/// the list's own move actions, so the icon carries no label.
class const _DragHandle({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ReorderableDragStartListener(
      index: index,
      child: SizedBox.square(
        dimension: 48,
        child: Icon(Icons.drag_handle, color: context.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// Tydzień: a card per day of the strip; a tap opens that day in Dzień.
class const _Week({
  required final List<TodayDayViewModel> days,
  required final Widget toggle,
  required final ValueChanged<int> onSelect,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        toggle,
        for (final (index, day) in days.indexed) _WeekCard(day: day, onTap: () => onSelect(index)),
      ],
    );
  }
}

/// "wt 25.11 … 2 wiz. · 7,4 km" (today's header highlighted), then time and
/// "name · town" per stop.
class const _WeekCard({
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

/// "Wolne." (or why the day is missing) and the way to Terminy.
class const _Empty({required final String text}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          Text(text, style: context.textTheme.bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton(
            onPressed: () => const DueRoute().go(context),
            child: Text(l10n.todayOpenDue),
          ),
        ],
      ),
    );
  }
}
