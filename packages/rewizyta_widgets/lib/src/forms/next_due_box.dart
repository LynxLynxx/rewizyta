import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// The tinted box that holds the next due date on the client form and the
/// visit sheet. Text inside it takes `context.appColors.soonForeground`.
class const NextDueBox({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.appColors.soonBackground,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm + AppSpacing.xs),
        child: child,
      ),
    );
  }
}
