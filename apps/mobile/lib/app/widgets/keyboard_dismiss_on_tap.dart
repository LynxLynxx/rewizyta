import 'package:material_ui/material_ui.dart';

/// Takes the focus off a field, which closes the keyboard, on a tap that no
/// widget below claims.
class const KeyboardDismissOnTap({required final Widget? child, super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Without this, screen readers and UI drivers see the whole app as one button.
      excludeFromSemantics: true,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: child,
    );
  }
}
