import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// "Edytuj" in the client card's app bar, once the client has loaded.
class const ClientCardEditAction({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final id = context.select<ClientDetailCubit, String?>((cubit) => cubit.state.client?.id);
    if (id == null) return const SizedBox.shrink();
    return TextButton(
      onPressed: () => ClientEditRoute(id: id).push<void>(context),
      child: Text(context.l10n.clientEdit),
    );
  }
}
