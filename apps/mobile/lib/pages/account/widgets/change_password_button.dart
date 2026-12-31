import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/account/change_password_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Opens the password change sheet, also offline. Off while an export runs: a
/// sheet on top would drop it.
class const ChangePasswordButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isExporting = context.select<AccountCubit, bool>((cubit) => cubit.state.isExporting);
    return OutlinedButton(
      onPressed: isExporting ? null : () => unawaited(ChangePasswordSheet.show(context)),
      child: Text(context.l10n.accountChangePassword),
    );
  }
}
