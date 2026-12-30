import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Adds the ticked contacts. Gone when there are no contacts to show:
/// permission refused or a failed read.
class const ContactsImportButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isHidden, count, isSaving) = context.select<ContactsImportCubit, (bool, int, bool)>(
      (cubit) => (
        cubit.state.status == ContactsImportStatus.denied ||
            cubit.state.status == ContactsImportStatus.failed,
        cubit.state.selected.length,
        cubit.state.isSaving,
      ),
    );
    if (isHidden) return const SizedBox.shrink();
    final l10n = context.l10n;
    return FilledButton(
      onPressed: count == 0 || isSaving ? null : () => context.read<ContactsImportCubit>().submit(),
      child: Text(count == 0 ? l10n.contactsImportSelect : l10n.contactsImportAdd(count)),
    );
  }
}
