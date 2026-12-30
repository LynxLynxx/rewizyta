import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/due/widgets/due_row.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

const _sectionPadding = EdgeInsets.fromLTRB(
  AppSpacing.md,
  AppSpacing.lg,
  AppSpacing.md,
  AppSpacing.sm,
);

/// The spinner, the failed read, or the two groups, an empty one with its note. It renders the
/// whole state, and `DueCubit` builds both lists fresh per emit, so there is
/// nothing narrower to select.
class const DueBody({super.key, required final ValueChanged<String> onOpenClient})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DueCubit, DueState>(
      builder: (context, state) {
        return switch (state.status) {
          ListStatus.loading => const Center(child: CircularProgressIndicator()),
          ListStatus.failed => EmptyMessage(text: context.l10n.listLoadFailed),
          ListStatus.ready => _DueGroups(
            overdue: state.overdue,
            upcoming: state.upcoming,
            autoReminders: state.autoReminders,
            onOpenClient: onOpenClient,
          ),
        };
      },
    );
  }
}

class const _DueGroups({
  required final List<DueListItemViewModel> overdue,
  required final List<DueListItemViewModel> upcoming,
  required final AutoReminders autoReminders,
  required final ValueChanged<String> onOpenClient,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final count = l10n.dueCount(overdue.length + upcoming.length);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              switch (autoReminders) {
                AutoReminders.on => '$count · ${l10n.dueRemindersOn}',
                AutoReminders.off => '$count · ${l10n.dueRemindersOff}',
                AutoReminders.unknown => count,
              },
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        for (final (label, color, items, none, noneBackground, noneForeground) in [
          (
            l10n.dueOverdueSection,
            context.appColors.overdueForeground,
            overdue,
            l10n.dueNoneOverdue,
            context.appColors.doneBackground,
            context.appColors.doneForeground,
          ),
          (
            l10n.dueUpcomingSection,
            context.appColors.accentText,
            upcoming,
            l10n.dueNoneUpcoming,
            context.appColors.laterBackground,
            context.appColors.laterForeground,
          ),
        ]) ...[
          SliverToBoxAdapter(
            child: SectionLabel(
              text: '$label · ${items.length}',
              color: color,
              padding: _sectionPadding,
            ),
          ),
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: _NoneNote(text: none, background: noneBackground, foreground: noneForeground),
            )
          else
            SliverList.builder(
              itemCount: items.length,
              itemBuilder: (context, index) => DueRow(
                key: ValueKey(items[index].id),
                item: items[index],
                onOpen: onOpenClient,
              ),
            ),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: AppSpacing.lg)),
      ],
    );
  }
}

/// "Nikt nie jest po terminie." under a group's label.
class const _NoneNote({
  required final String text,
  required final Color background,
  required final Color foreground,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(text, style: context.textTheme.bodyMedium?.copyWith(color: foreground)),
        ),
      ),
    );
  }
}
