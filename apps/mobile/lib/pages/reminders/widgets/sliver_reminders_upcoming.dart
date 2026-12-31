import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/reminders/widgets/sliver_reminders_section.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The SMS of the next 30 days, or that there are none. A sliver.
class const SliverRemindersUpcoming({super.key, required final ValueChanged<String> onOpenClient})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final items = context.select<RemindersCubit, List<ReminderListItemViewModel>>(
      (cubit) => cubit.state.upcoming,
    );
    final l10n = context.l10n;
    return SliverRemindersSection(
      label: l10n.remindersUpcoming,
      color: context.appColors.accentText,
      items: items,
      emptyText: l10n.remindersNoneUpcoming,
      onOpenClient: onOpenClient,
    );
  }
}
