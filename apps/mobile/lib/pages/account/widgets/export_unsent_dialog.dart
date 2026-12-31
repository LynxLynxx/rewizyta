import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Asks whether to export although [count] changes have not reached the server,
/// so the file would not hold them.
Future<bool> confirmExportWithoutUnsent(BuildContext context, int count) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.accountExportUnsentQuestion),
      content: Text(l10n.accountExportUnsent(count)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.accountExportAnyway),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
