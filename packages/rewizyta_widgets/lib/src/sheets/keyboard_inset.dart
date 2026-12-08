import 'package:material_ui/material_ui.dart';

/// Lifts a sheet with a text field above the keyboard.
class const KeyboardInset({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: child,
    );
  }
}
