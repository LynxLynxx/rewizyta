import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/export_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/pop_if_current.dart';
import 'package:rewizyta/pages/clients/widgets/client_card.dart';
import 'package:rewizyta/pages/clients/widgets/client_card_edit_action.dart';
import 'package:rewizyta/pages/clients/widgets/client_card_visit_bar.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The client card. Pops with `true` after a delete, so the screen that
/// pushed it can offer the undo.
class const ClientDetailPage({super.key, required final String id}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => Dependencies.instance.get<ClientDetailCubit>()..init(id)),
        // For the export only, so no init().
        BlocProvider(create: (context) => Dependencies.instance.get<AccountCubit>()),
      ],
      child: const ClientDetailView(),
    );
  }
}

@visibleForTesting
class const ClientDetailView({super.key}) extends StatefulWidget {
  @override
  State<ClientDetailView> createState() => _ClientDetailViewState();
}

class _ClientDetailViewState()
    extends State<ClientDetailView>
    with
        ErrorHandlerStateMixin<ClientDetailCubit, ClientDetailView>,
        SignalHandlerStateMixin<ClientDetailCubit, ClientDetailSignal, ClientDetailView>,
        ExportStateMixin<ClientDetailView> {
  @override
  void handleSignal(ClientDetailSignal signal) {
    switch (signal) {
      case ClientDetailSignal.deleted:
        context.popIfCurrent(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const BackAppBar(actions: [ClientCardEditAction()]),
      body: ClientCard(onExport: (clientId) => unawaited(startExport(clientId: clientId))),
      bottomNavigationBar: const ClientCardVisitBar(),
    );
  }
}
