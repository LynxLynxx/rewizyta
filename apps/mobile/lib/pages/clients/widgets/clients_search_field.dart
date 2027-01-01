import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

// The read in build is the field's one-time initialValue.
// ignore_for_file: leancode_lint/avoid_context_read_in_build

/// Selects no state, so a keystroke does not rebuild the field that took it.
/// The query outlives the field, which is gone while there are no clients, so a
/// new field starts from it.
class const ClientsSearchField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: LimitedField(
        limit: TextLimits.name,
        initialValue: context.read<ClientsCubit>().state.query,
        builder: (controller, formatters) => TextFormField(
          controller: controller,
          inputFormatters: formatters,
          onChanged: (query) => context.read<ClientsCubit>().search(query),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(hintText: context.l10n.clientsSearchHint),
        ),
      ),
    );
  }
}
