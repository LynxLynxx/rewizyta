import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta/common/pop_if_current.dart';
import 'package:rewizyta/pages/account/submit_from_sheet.dart';
import 'package:rewizyta/pages/account/widgets/submit_busy_indicator.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

class const ChangePasswordSubmitButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSubmit, isBusy) = context.select<ChangePasswordCubit, (bool, bool)>(
      (cubit) => (cubit.state.canSubmit, cubit.state.status == ChangePasswordStatus.saving),
    );
    return NeedsInternet(
      onPressed: canSubmit ? () => unawaited(_submit(context)) : null,
      builder: (onPressed) => FilledButton(
        onPressed: onPressed,
        child: isBusy ? const SubmitBusyIndicator() : Text(context.l10n.resetPasswordSubmit),
      ),
    );
  }

  static Future<void> _submit(BuildContext context) async {
    final cubit = context.read<ChangePasswordCubit>();
    // A second tap before the rebuild: it runs nothing, so it clears nothing.
    if (!cubit.state.canSubmit) return;
    await submitFromSheet(
      context,
      submit: () async {
        final (:isChanged, :error) = await cubit.submit();
        return (isDone: isChanged, error: error);
      },
      successText: (context) => context.l10n.accountPasswordChanged,
      failureText: (context, error) => ChangePasswordState.isRefusedPassword(error)
          ? context.l10n.accountPasswordWrong
          : error.message(context),
      onDone: () {
        if (!context.mounted) return;
        // Only a confirmed change offers the password for saving.
        TextInput.finishAutofillContext();
        context.popIfCurrent();
      },
    );
  }
}
