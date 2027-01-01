import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta/pages/account/submit_from_sheet.dart';
import 'package:rewizyta/pages/account/widgets/submit_busy_indicator.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const DeleteAccountSubmitButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSubmit, isBusy) = context.select<DeleteAccountCubit, (bool, bool)>(
      (cubit) => (cubit.state.canSubmit, cubit.state.status == DeleteAccountStatus.deleting),
    );
    return NeedsInternet(
      onPressed: canSubmit ? () => unawaited(_submit(context)) : null,
      builder: (onPressed) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: context.colorScheme.error,
          foregroundColor: context.colorScheme.onError,
        ),
        onPressed: onPressed,
        child: isBusy ? const SubmitBusyIndicator() : Text(context.l10n.accountDeleteSubmit),
      ),
    );
  }

  /// It never pops the sheet: the router's gate removes it.
  static Future<void> _submit(BuildContext context) async {
    final cubit = context.read<DeleteAccountCubit>();
    // A second tap before the rebuild: it runs nothing, so it clears nothing.
    if (!cubit.state.canSubmit) return;
    await submitFromSheet(
      context,
      submit: () async {
        final (:isDeleted, :error) = await cubit.submit();
        return (isDone: isDeleted, error: error);
      },
      successText: (context) => context.l10n.accountDeleted,
      failureText: (context, error) => DeleteAccountState.isRefusedPassword(error)
          ? context.l10n.accountPasswordWrong
          : error.message(context),
    );
  }
}
