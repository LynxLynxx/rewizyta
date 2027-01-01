// The password change sheet's two fields. Neither submits from the keyboard: the
// button alone checks the connection.

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const ChangePasswordCurrentField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isEditing, isWrong) = context.select<ChangePasswordCubit, (bool, bool)>(
      (cubit) => (cubit.state.isEditing, cubit.state.isWrongPassword),
    );
    final l10n = context.l10n;
    return PasswordField(
      label: l10n.accountCurrentPassword,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ChangePasswordCubit>().state.currentPassword,
      onChanged: (value) => context.read<ChangePasswordCubit>().update(currentPassword: value),
      enabled: isEditing,
      errorText: isWrong ? l10n.accountPasswordWrong : null,
      textInputAction: TextInputAction.next,
    );
  }
}

class const ChangePasswordNewField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<ChangePasswordCubit, bool>((cubit) => cubit.state.isEditing);
    final l10n = context.l10n;
    return PasswordField(
      label: l10n.resetPasswordNewPassword,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<ChangePasswordCubit>().state.newPassword,
      onChanged: (value) => context.read<ChangePasswordCubit>().update(newPassword: value),
      enabled: isEditing,
      isNewPassword: true,
      helperText: l10n.signInNewPasswordHelper(minPasswordLength),
    );
  }
}
