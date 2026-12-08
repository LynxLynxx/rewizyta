import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// Why there is nothing to show, centred, with an optional way out. Takes only
/// the height it needs, so wrap it in a `Center` to centre it on the screen.
class const EmptyMessage({super.key, required final String text, final Widget? action})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final message = Text(text, style: context.textTheme.bodyLarge, textAlign: TextAlign.center);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      // No Column without an action: a bare Text clips quietly when the
      // keyboard leaves it too little height, a Column would overflow.
      child: action == null
          ? message
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                message,
                const SizedBox(height: AppSpacing.md),
                action!,
              ],
            ),
    );
  }
}
