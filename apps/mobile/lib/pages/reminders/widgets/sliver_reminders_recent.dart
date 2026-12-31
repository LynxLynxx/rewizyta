import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/reminders/widgets/sliver_reminders_section.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// What happened to the SMS of the last 30 days; nothing without any. A sliver.
class const SliverRemindersRecent({super.key, required final ValueChanged<String> onOpenClient})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final items = context.select<RemindersCubit, List<ReminderListItemViewModel>>(
      (cubit) => cubit.state.recent,
    );
    if (items.isEmpty) return const SliverToBoxAdapter();
    return SliverRemindersSection(
      label: context.l10n.remindersRecent,
      color: context.appColors.text2,
      items: items,
      onOpenClient: onOpenClient,
    );
  }
}
