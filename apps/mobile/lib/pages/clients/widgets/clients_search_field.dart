import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Reads no state, so a keystroke does not rebuild the field that took it.
class const ClientsSearchField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: TextField(
        onChanged: (query) => context.read<ClientsCubit>().search(query),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: context.l10n.clientsSearchHint),
      ),
    );
  }
}
