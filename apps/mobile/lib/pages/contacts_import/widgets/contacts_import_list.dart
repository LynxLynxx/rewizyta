import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_row_tile.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The contacts.
class const ContactsImportList({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The stored list: the same one after a tick, so comparing it costs nothing.
    final rows = context.select<ContactsImportCubit, List<ContactsImportRowViewModel>>(
      (cubit) => cubit.state.rows,
    );
    return _ContactsImportList(rows: rows);
  }
}

class const _ContactsImportList({
  required final List<ContactsImportRowViewModel> rows,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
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
