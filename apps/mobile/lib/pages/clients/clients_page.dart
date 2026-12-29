import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/clients/widgets/clients_body.dart';
import 'package:rewizyta/pages/clients/widgets/clients_count.dart';
import 'package:rewizyta/pages/contacts_import/contacts_import_sheet.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Page = the only place that touches DI. `ClientsView` is a plain widget a
/// test can pump with a mock cubit.
class const ClientsPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<ClientsCubit>()..init(),
      child: const ClientsView(),
    );
  }
}

@visibleForTesting
class const ClientsView({super.key}) extends StatefulWidget {
  @override
  State<ClientsView> createState() => _ClientsViewState();
}

class _ClientsViewState()
    extends State<ClientsView>
    with ErrorHandlerStateMixin<ClientsCubit, ClientsView> {
  /// The form pops with the new client's id; the card opens from here, so
  /// its delete still comes back to this list for the undo.
  Future<void> _addClient() async {
    final id = await const ClientNewRoute().push<String>(context);
    if (id != null && mounted) await _openClient(id);
  }

  Future<void> _openClient(String id) {
    final cubit = context.read<ClientsCubit>();
    return openClientCard(context, id, onUndo: () => cubit.restoreClient(id));
  }

  Future<void> _importContacts() async {
    final added = await ContactsImportSheet.show(context);
    if (added == null || added == 0 || !mounted) return;
    ScaffoldMessenger.of(context).showWriteConfirmation(context.l10n.contactsImportAdded(added));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.clientsTitle),
        actions: const [ClientsCount()],
      ),
      body: ClientsBody(onAdd: _addClient, onImport: _importContacts, onOpen: _openClient),
    );
  }
}
