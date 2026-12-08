import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The live "Następny przegląd", or what keeps it from showing.
class const ClientFormNextDueBox({super.key, required final ClientFormEquipmentRow row})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textStyle = context.textTheme.bodyMedium?.copyWith(
      color: context.appColors.soonForeground,
    );
    return NextDueBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          if (row.nextDueLabel != null)
            LabelValueRow(
              label: l10n.clientFormNextDue,
              value: row.nextDueLabel!,
              style: textStyle,
              valueWeight: FontWeight.w600,
            ),
          if (row.status != null)
            DueStatusTag(status: row.status!)
          else
            Text(
              row.lastVisitError?.localizedMessage(l10n) ?? l10n.clientFormLastVisitEmpty,
              style: textStyle,
            ),
        ],
      ),
    );
  }
}
