import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A word on a tinted, rounded box: the shape of every status tag.
class const StatusTag({
  super.key,
  required final String label,
  required final Color background,
  required final Color foreground,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.tag),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 2),
        child: Text(
          label,
          style: context.textTheme.labelMedium?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
