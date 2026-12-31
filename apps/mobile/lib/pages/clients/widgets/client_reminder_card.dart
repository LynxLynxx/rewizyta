import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One SMS reminder in the history: when, how it went and, if it failed, why.
class const ClientReminderCard({
  super.key,
  required final ClientReminderViewModel reminder,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    return MergeSemantics(
      child: Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xs,
            children: [
              // Wraps: the tag does not fit beside the date at large text.
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  Text(
                    reminder.dateLabel,
                    style: textTheme.bodyLarge?.copyWith(
                      fontFamily: AppFonts.mono,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(l10n.clientSms, style: textTheme.bodyMedium),
                  SmsStatusTag(status: reminder.status),
                ],
              ),
              if (reminder.failure != null)
                Text(
                  reminder.failure!.localizedLabel(l10n),
                  style: textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
