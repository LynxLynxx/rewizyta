import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// What stands in place of the contacts: loading, refused, failed, none.
class const ContactsImportPlaceholder({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final status = context.select<ContactsImportCubit, ContactsImportStatus>(
      (cubit) => cubit.state.status,
    );
    return _ContactsImportPlaceholder(status: status);
  }
}

class const _ContactsImportPlaceholder({
  required final ContactsImportStatus status,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (status) {
      ContactsImportStatus.loading => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.md,
        children: [const CircularProgressIndicator(), Text(l10n.contactsImportLoading)],
      ),
      ContactsImportStatus.denied => Text(l10n.errorContactsPermissionDenied),
      ContactsImportStatus.failed => Text(l10n.errorGenericTitle),
      // Read, and no contact has a number.
      ContactsImportStatus.ready => Text(l10n.contactsImportEmpty),
    };
  }
}
