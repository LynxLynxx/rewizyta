import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// Why there is nothing to show, as a card: an optional [title], the [text]
/// and an optional way out. It sits in the flow of the screen, left-aligned;
/// it takes the height it needs, so a caller that can lose height to the
/// keyboard wraps it in a `SingleChildScrollView`.
class const EmptyMessage({
  super.key,
  final String? title,
  required final String text,
  final Widget? action,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              if (title != null)
                Text(title!, style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
              Text(
                text,
                style: textTheme.bodyMedium?.copyWith(
                  color: context.appColors.text2,
                  height: 1.45,
                ),
              ),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}
