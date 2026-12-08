import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "PO TERMINIE" / "NAJBLIŻSZE 60 DNI" above a group of the due list.
class const DueSectionLabel({super.key, required final String text, required final Color color})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SectionLabel(
      text: text,
      color: color,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
      ),
    );
  }
}
