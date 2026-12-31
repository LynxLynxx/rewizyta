import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/reminders/widgets/reminder_row.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A label over its rows, or over [emptyText] when there are none. A sliver.
class const SliverRemindersSection({
  super.key,
  required final String label,
  required final Color color,
  required final List<ReminderListItemViewModel> items,
  required final ValueChanged<String> onOpenClient,
  final String? emptyText,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: SectionLabel(
            text: label,
            color: color,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
            ),
          ),
        ),
        if (items.isEmpty)
          if (emptyText case final text?) SliverToBoxAdapter(child: EmptyMessage(text: text)),
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, index) => ReminderRow(
            key: ValueKey(items[index].id),
            item: items[index],
            onOpen: onOpenClient,
          ),
        ),
      ],
    );
  }
}
