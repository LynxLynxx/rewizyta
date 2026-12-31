import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Back and a tap outside do nothing while the change runs. A swipe still closes
/// the sheet.
class const ChangePasswordPopScope({super.key, required final Widget child})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<ChangePasswordCubit, bool>((cubit) => cubit.state.isEditing);
    return PopScope(canPop: isEditing, child: child);
  }
}
