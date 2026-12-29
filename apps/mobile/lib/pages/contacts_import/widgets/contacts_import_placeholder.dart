import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// What stands in place of the contacts: loading, refused, failed, none.
class const ContactsImportPlaceholder({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isLoading, isDenied, isFailed) = context.select<ContactsImportCubit, (bool, bool, bool)>(
      (cubit) => (cubit.state.isLoading, cubit.state.isDenied, cubit.state.isFailed),
    );
    return _ContactsImportPlaceholder(
      isLoading: isLoading,
      isDenied: isDenied,
      isFailed: isFailed,
    );
  }
}

class const _ContactsImportPlaceholder({
  required final bool isLoading,
  required final bool isDenied,
  required final bool isFailed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (isLoading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.md,
        children: [const CircularProgressIndicator(), Text(l10n.contactsImportLoading)],
      );
    }
    if (isDenied) return Text(l10n.errorContactsPermissionDenied);
    if (isFailed) return Text(l10n.errorGenericTitle);
    return Text(l10n.contactsImportEmpty);
  }
}
