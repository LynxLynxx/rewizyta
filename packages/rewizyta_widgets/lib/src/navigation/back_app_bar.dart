import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/navigation/back_link.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// The app bar of a pushed screen: [BackLink] in place of a title.
class const BackAppBar({super.key, final List<Widget>? actions})
    extends StatelessWidget
    implements PreferredSizeWidget {
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: AppSpacing.xs,
      title: const BackLink(),
      actions: actions,
    );
  }
}
