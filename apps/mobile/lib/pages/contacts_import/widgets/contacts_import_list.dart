import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_row_tile.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The contacts, or what stands in their place: loading, refused, failed, none.
class const ContactsImportList({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The stored list, not a built one, so a tick does not rebuild the list.
    final (isLoading, isDenied, isFailed, rows) = context
        .select<ContactsImportCubit, (bool, bool, bool, List<ContactsImportRow>)>(
          (cubit) => (
            cubit.state.isLoading,
            cubit.state.isDenied,
            cubit.state.isFailed,
            cubit.state.rows,
          ),
        );
    return _ContactsImportList(
      isLoading: isLoading,
      isDenied: isDenied,
      isFailed: isFailed,
      rows: rows,
    );
  }
}

class const _ContactsImportList({
  required final bool isLoading,
  required final bool isDenied,
  required final bool isFailed,
  required final List<ContactsImportRow> rows,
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
    if (rows.isEmpty) return Text(l10n.contactsImportEmpty);
    return Card(
      clipBehavior: Clip.antiAlias,
      // shrinkWrap under the sheet's bounded height: the card hugs a short
      // list, and a long one still builds only the rows in view.
      child: ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: rows.length,
        itemBuilder: (context, index) => ContactsImportRowTile(
          key: ValueKey(rows[index].phone),
          row: rows[index],
          isFirst: index == 0,
        ),
      ),
    );
  }
}
