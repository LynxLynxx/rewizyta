import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/forms/field_label.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A label above the input, as in the design. Above rather than inside,
/// because the 1.5 px input border alone falls short of 3:1 on white
/// (`docs/DESIGN_BRIEF.md`, "Accessibility"). Merged, so a screen reader
/// announces the label with the field.
class const LabeledField({
  super.key,
  required final String label,
  required final Widget child,

  /// Under the input, and read apart from it.
  final Widget? footer,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final field = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(label: label),
          child,
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: switch (footer) {
        null => field,
        final footer => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [field, footer],
        ),
      },
    );
  }
}
