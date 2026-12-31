import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_reminder_card.dart';
import 'package:rewizyta/pages/clients/widgets/client_visit_card.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The history on the client card: visits and SMS reminders in one lazy list.
class const SliverClientHistory({super.key, required final ClientDetailViewModel client})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.colorScheme.onSurfaceVariant;
    final mutedStyle = context.textTheme.bodyMedium?.copyWith(color: muted);
    return SliverMainAxisGroup(
      slivers: [
        SliverList.list(
          children: [
            SectionLabel(
              text: l10n.clientHistory,
              color: muted,
              padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
            ),
            // A failed read never says the history is empty.
            if (client.remindersFailed)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(l10n.listLoadFailed, style: mutedStyle),
              )
            else if (client.history.isEmpty)
              Text(l10n.clientHistoryEmpty, style: mutedStyle),
          ],
        ),
        SliverList.builder(
          itemCount: client.history.length,
          itemBuilder: (context, index) => switch (client.history[index]) {
            final ClientVisitViewModel visit => ClientVisitCard(
              key: ValueKey(visit.id),
              clientId: client.id,
              visit: visit,
            ),
            final ClientReminderViewModel reminder => ClientReminderCard(
              key: ValueKey(reminder.id),
              reminder: reminder,
            ),
          },
        ),
      ],
    );
  }
}
