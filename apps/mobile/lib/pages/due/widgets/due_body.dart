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

/// The spinner, the empty message or the two groups. It renders the whole
/// state, and `DueCubit` builds both lists fresh per emit, so there is nothing
/// narrower to select.
class const DueBody({super.key, required final ValueChanged<String> onOpenClient})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DueCubit, DueState>(
      builder: (context, state) {
        if (state.isLoading) return const Center(child: CircularProgressIndicator());
        if (state.isEmpty) return Center(child: EmptyMessage(text: context.l10n.dueEmpty));
        return _DueGroups(
          overdue: state.overdue,
          upcoming: state.upcoming,
          onOpenClient: onOpenClient,
        );
      },
    );
  }
}

class const _DueGroups({
  required final List<DueListItemViewModel> overdue,
  required final List<DueListItemViewModel> upcoming,
  required final ValueChanged<String> onOpenClient,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              l10n.dueCount(overdue.length + upcoming.length),
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        for (final (label, color, items) in [
          (l10n.dueOverdueSection, context.appColors.overdueForeground, overdue),
          (l10n.dueUpcomingSection, context.appColors.accentText, upcoming),
        ])
          if (items.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionLabel(text: label, color: color, padding: _sectionPadding),
            ),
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
