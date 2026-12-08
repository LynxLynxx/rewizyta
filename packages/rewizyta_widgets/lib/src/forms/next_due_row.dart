import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/src/layout/label_value_row.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// "Następny przegląd" and its date, the row inside a `NextDueBox`.
class const NextDueRow({super.key, required final String date}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LabelValueRow(
      label: context.l10n.clientFormNextDue,
      value: date,
      style: context.textTheme.bodyMedium?.copyWith(color: context.appColors.soonForeground),
      valueWeight: FontWeight.w600,
    );
  }
}
