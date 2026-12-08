import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// The label above a field or a group of chips, with its gap.
class const FieldLabel({super.key, required final String label}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(label, style: context.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
    );
  }
}
