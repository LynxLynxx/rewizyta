import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One SMS: who, which day, and its status or why it will not go; a tap opens the card.
class const ReminderRow({
  super.key,
  required final ReminderListItemViewModel item,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BottomHairline(
      child: ListTile(
        title: Text(item.clientName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(l10n.weekdayDate(formatWeekday(l10n, item.day), formatDayMonth(item.day))),
            if (item.status case final status?) SmsStatusTag(status: status),
            if (item.problem case final problem?)
              Text(
                switch (problem) {
                  ReminderProblem.afterPeriod => l10n.remindersAfterPeriod,
                  ReminderProblem.foreignNumber => l10n.remindersForeignNumber,
                },
                style: TextStyle(color: context.appColors.overdueForeground),
              ),
          ],
        ),
        onTap: () => onOpen(item.clientId),
      ),
    );
  }
}
