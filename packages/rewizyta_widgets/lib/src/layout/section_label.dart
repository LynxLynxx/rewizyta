import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// An upper-case label above a group, in [color].
class const SectionLabel({
  super.key,
  required final String text,
  required final Color color,
  final EdgeInsetsGeometry padding = EdgeInsets.zero,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        text.toUpperCase(),
        style: context.textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
