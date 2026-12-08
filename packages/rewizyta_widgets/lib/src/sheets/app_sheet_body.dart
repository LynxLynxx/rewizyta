import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// The content of a bottom sheet: its title and fields in a stretched column,
/// scrollable under the keyboard.
class const AppSheetBody({super.key, required final List<Widget> children})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
