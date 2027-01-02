import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A transparent status bar with dark icons, for the paper background.
SystemUiOverlayStyle pageStatusBarStyle(ColorScheme colors) => SystemUiOverlayStyle(
  statusBarColor: colors.surface.withValues(alpha: 0),
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
);

/// [pageStatusBarStyle] for every screen. A screen without an app bar sets no
/// style of its own and would keep the platform's; a region deeper in the tree
/// still overrides this one.
class const StatusBarStyle({required final Widget child, super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: pageStatusBarStyle(context.colorScheme),
      child: child,
    );
  }
}
