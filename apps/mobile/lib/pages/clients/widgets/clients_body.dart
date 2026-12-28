import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/clients_list.dart';
import 'package:rewizyta/pages/clients/widgets/clients_search_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Below the app bar: the spinner, or the add and import buttons over the
/// searchable list.
class const ClientsBody({
  super.key,
  required final VoidCallback onAdd,
  required final VoidCallback onImport,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isLoading, isEmpty) = context.select<ClientsCubit, (bool, bool)>(
      (cubit) => (cubit.state.isLoading, cubit.state.isEmpty),
    );
    if (isLoading) return const Center(child: CircularProgressIndicator());
    return _ClientsBody(isEmpty: isEmpty, onAdd: onAdd, onImport: onImport, onOpen: onOpen);
  }
}

class const _ClientsBody({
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
        if (!isEmpty) const ClientsSearchField(),
        Expanded(
          child: isEmpty
              ? SingleChildScrollView(
                  child: EmptyMessage(
                    title: context.l10n.clientsEmpty,
                    text: context.l10n.clientsEmptyHint,
                  ),
                )
              : ClientsList(onAdd: onAdd, onOpen: onOpen),
        ),
      ],
    );
  }
}
