// The deletion sheet's two fields. Neither submits from the keyboard: the button
// alone checks the connection.

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const DeleteAccountPasswordField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isEditing, isWrong) = context.select<DeleteAccountCubit, (bool, bool)>(
      (cubit) => (cubit.state.isEditing, cubit.state.isWrongPassword),
    );
    final l10n = context.l10n;
    return PasswordField(
      label: l10n.signInPassword,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<DeleteAccountCubit>().state.password,
      onChanged: (value) => context.read<DeleteAccountCubit>().update(password: value),
      enabled: isEditing,
      errorText: isWrong ? l10n.accountPasswordWrong : null,
      textInputAction: TextInputAction.next,
    );
  }
}

class const DeleteAccountWordField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<DeleteAccountCubit, bool>((cubit) => cubit.state.isEditing);
    final l10n = context.l10n;
    return LimitedField(
      label: l10n.accountDeleteWordLabel(l10n.accountDeleteWord),
      limit: TextLimits.shortValue,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: context.read<DeleteAccountCubit>().state.word,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => context.read<DeleteAccountCubit>().update(word: value),
        enabled: isEditing,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
      ),
    );
  }
}
