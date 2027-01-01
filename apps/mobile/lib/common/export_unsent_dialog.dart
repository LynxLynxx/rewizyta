import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Asks whether to export although [count] changes have not reached the server,
/// so the file would not hold them.
Future<bool> confirmExportWithoutUnsent(BuildContext context, int count) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: l10n.accountExportUnsentQuestion,
      message: l10n.accountExportUnsent(count),
      action: l10n.accountExportAnyway,
      cancel: l10n.cancel,
    ),
  );
  return confirmed ?? false;
}
