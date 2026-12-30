import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Adds the ticked contacts, and says when that failed. Gone when there are no
/// contacts to show: permission refused or a failed read.
class const ContactsImportButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isHidden, count, saving) = context
        .select<ContactsImportCubit, (bool, int, ContactsImportSaving)>(
          (cubit) => (
            cubit.state.status == ContactsImportStatus.denied ||
                cubit.state.status == ContactsImportStatus.failed,
            cubit.state.selected.length,
            cubit.state.saving,
          ),
        );
    if (isHidden) return const SizedBox.shrink();
    return _ContactsImportButton(
      count: count,
      saving: saving,
      onPressed: () => context.read<ContactsImportCubit>().submit(),
    );
  }
}

class const _ContactsImportButton({
  required final int count,
  required final ContactsImportSaving saving,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // One child of the sheet's column, so no gap is left without the message.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        // Inside the sheet: a snackbar would be drawn under it.
        if (saving == ContactsImportSaving.failed)
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.contactsImportFailed,
              style: context.textTheme.bodyMedium?.copyWith(color: context.colorScheme.error),
            ),
          ),
        FilledButton(
          onPressed: count == 0 || saving == ContactsImportSaving.saving ? null : onPressed,
          child: Text(count == 0 ? l10n.contactsImportSelect : l10n.contactsImportAdd(count)),
        ),
      ],
    );
  }
}
