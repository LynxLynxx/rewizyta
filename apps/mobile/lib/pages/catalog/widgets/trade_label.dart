import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A trade's name above its service types.
class const TradeLabel({super.key, required final String name}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SectionLabel(
      text: name,
      color: context.appColors.accentText,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
      ),
    );
  }
}
