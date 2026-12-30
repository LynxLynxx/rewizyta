import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/clients_list.dart';
import 'package:rewizyta/pages/clients/widgets/clients_search_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Below the app bar: the spinner, or the add and import buttons over the
/// searchable list. After a failed read the message stands where the list would.
class const ClientsBody({
  super.key,
  required final VoidCallback onAdd,
  required final VoidCallback onImport,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (status, isEmpty) = context.select<ClientsCubit, (ListStatus, bool)>(
      (cubit) => (cubit.state.status, cubit.state.isEmpty),
    );
    if (status == ListStatus.loading) return const Center(child: CircularProgressIndicator());
    return _ClientsBody(
      status: status,
      isEmpty: isEmpty,
      onAdd: onAdd,
      onImport: onImport,
      onOpen: onOpen,
    );
  }
}

class const _ClientsBody({
  required final ListStatus status,
  required final bool isEmpty,
  required final VoidCallback onAdd,
  required final VoidCallback onImport,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: FilledButton(onPressed: onAdd, child: Text(context.l10n.clientsAdd)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
          child: OutlinedButton(onPressed: onImport, child: Text(context.l10n.contactsImport)),
        ),
        if (status != ListStatus.failed && !isEmpty) const ClientsSearchField(),
        Expanded(
          child: switch (status) {
            ListStatus.failed => SingleChildScrollView(
              child: EmptyMessage(text: context.l10n.listLoadFailed),
            ),
            _ when isEmpty => SingleChildScrollView(
              child: EmptyMessage(
                title: context.l10n.clientsEmpty,
                text: context.l10n.clientsEmptyHint,
              ),
            ),
            _ => ClientsList(onAdd: onAdd, onOpen: onOpen),
          },
        ),
      ],
    );
  }
}
