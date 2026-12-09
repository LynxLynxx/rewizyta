import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The clients that match the search.
class const ClientsList({
  super.key,
  required final VoidCallback onAdd,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (items, query) = context.select<ClientsCubit, (List<ClientListItemViewModel>, String)>(
      (cubit) => (cubit.state.items, cubit.state.query),
    );
    return _ClientsList(items: items, query: query, onAdd: onAdd, onOpen: onOpen);
  }
}

class const _ClientsList({
  required final List<ClientListItemViewModel> items,
  required final String query,
  required final VoidCallback onAdd,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final visible = ClientsState.matching(items, query);
    if (visible.isEmpty) {
      final l10n = context.l10n;
      // Scrolls so the keyboard, up while the user types the query, never
      // overflows it.
      return SingleChildScrollView(
        child: EmptyMessage(
          title: l10n.clientsNoResults,
          text: l10n.clientsNoResultsHint(query.trim()),
          action: OutlinedButton(onPressed: onAdd, child: Text(l10n.clientsAddFromSearch)),
        ),
      );
    }
    return ListView.separated(
      itemCount: visible.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = visible[index];
        return ListTile(
          key: ValueKey(item.id),
          title: Text(item.name),
          subtitle: Text(item.addressLabel ?? context.l10n.clientNoAddress),
          trailing: item.status == null ? null : DueStatusTag(status: item.status!),
          onTap: () => onOpen(item.id),
        );
      },
    );
  }
}
