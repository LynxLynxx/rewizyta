import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One piece of equipment on the client card: what, its status and its dates.
class const ClientEquipmentCard({super.key, required final ClientEquipmentViewModel equipment})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final title = Text(
      equipment.serviceType?.localizedName(l10n) ?? '',
      style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    final tag = DueStatusTag(status: equipment.status);
    // At large text a trailing tag leaves the title no room, so it moves under.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return MergeSemantics(
      child: Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stacked)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.xs,
                  children: [title, tag],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: AppSpacing.sm,
                  children: [
                    Expanded(child: title),
                    tag,
                  ],
                ),
              if (equipment.label != null)
                Text(
                  equipment.label!,
                  style: textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
                ),
              if (equipment.lastVisitLabel != null)
                _DateRow(label: l10n.clientFormLastVisit, date: equipment.lastVisitLabel!),
              if (equipment.nextDueLabel != null)
                _DateRow(label: l10n.clientFormNextDue, date: equipment.nextDueLabel!),
            ],
          ),
        ),
      ),
    );
  }
}

class const _DateRow({required final String label, required final String date})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final style = context.textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      // A Wrap, so at large text the date drops to its own line.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(label, style: style),
          Text(date, style: style?.copyWith(fontFamily: AppFonts.mono)),
        ],
      ),
    );
  }
}
