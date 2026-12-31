import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/pop_if_current.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

class const ChangePasswordCancelButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<ChangePasswordCubit, bool>((cubit) => cubit.state.isEditing);
    return TextButton(
      onPressed: isEditing ? () => context.popIfCurrent() : null,
      child: Text(context.l10n.cancel),
    );
  }
}
