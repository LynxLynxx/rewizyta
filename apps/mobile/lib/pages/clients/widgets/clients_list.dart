import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The clients that match the search.
class const ClientsList({super.key, required final ValueChanged<String> onOpen})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // Not `visibleItems`: it builds a new list per call, so would always differ.
    final (items, query) = context.select<ClientsCubit, (List<ClientListItemViewModel>, String)>(
      (cubit) => (cubit.state.items, cubit.state.query),
    );
    return _ClientsList(items: items, query: query, onOpen: onOpen);
  }
}

class const _ClientsList({
  required final List<ClientListItemViewModel> items,
  required final String query,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final visible = items.where((item) => item.matches(query)).toList();
    if (visible.isEmpty) {
      return Center(child: EmptyMessage(text: context.l10n.clientsNoResults));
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
