import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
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
    return BlocProvider(
      create: (context) => Dependencies.instance.get<ClientDetailCubit>()..init(id),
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
        SignalHandlerStateMixin<ClientDetailCubit, ClientDetailSignal, ClientDetailView> {
  @override
  void handleSignal(ClientDetailSignal signal) {
    switch (signal) {
      case ClientDetailSignal.deleted:
        context.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.xs,
        title: const BackLink(),
        actions: const [ClientCardEditAction()],
      ),
      body: const ClientCard(),
      bottomNavigationBar: const ClientCardVisitBar(),
    );
  }
}
