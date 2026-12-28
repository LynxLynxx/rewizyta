import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Adds the ticked contacts. Gone when the permission was refused.
class const ContactsImportButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isDenied, count, isSaving) = context.select<ContactsImportCubit, (bool, int, bool)>(
      (cubit) => (cubit.state.isDenied, cubit.state.selected.length, cubit.state.isSaving),
    );
    if (isDenied) return const SizedBox.shrink();
    final l10n = context.l10n;
    return FilledButton(
      onPressed: count == 0 || isSaving ? null : () => context.read<ContactsImportCubit>().submit(),
      child: Text(count == 0 ? l10n.contactsImportSelect : l10n.contactsImportAdd(count)),
    );
  }
}
