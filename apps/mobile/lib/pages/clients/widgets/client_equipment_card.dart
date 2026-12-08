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
    return MergeSemantics(
      child: Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      equipment.serviceType?.localizedName(l10n) ?? '',
                      style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  DueStatusTag(status: equipment.status),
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
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: LabelValueRow(label: label, value: date, style: context.textTheme.bodyMedium),
    );
  }
}
