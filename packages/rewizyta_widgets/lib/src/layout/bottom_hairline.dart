import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// The hairline under a list row.
class const BottomHairline({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colorScheme.outlineVariant)),
      ),
      child: child,
    );
  }
}
