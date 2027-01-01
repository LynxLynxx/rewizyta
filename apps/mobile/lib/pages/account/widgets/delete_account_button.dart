import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta/pages/account/delete_account_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Opens the deletion sheet. Off while an export runs: a sheet on top would
/// drop it. [onExport] runs once the sheet has closed to export first.
class const DeleteAccountButton({super.key, required final VoidCallback onExport})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isExporting = context.select<AccountCubit, bool>((cubit) => cubit.state.isExporting);
    return NeedsInternet(
      onPressed: isExporting ? null : () => unawaited(_open(context)),
      builder: (onPressed) => TextButton(
        style: TextButton.styleFrom(foregroundColor: context.colorScheme.error),
        onPressed: onPressed,
        child: Text(context.l10n.accountDelete),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    if (await DeleteAccountSheet.show(context) ?? false) onExport();
  }
}
