import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Add (no [id]) or edit a client. A new client pops with its id, an edit
/// with nothing.
class const ClientFormPage({super.key, final String? id}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<ClientFormCubit>()..init(id),
      child: const ClientFormView(),
    );
  }
}

@visibleForTesting
class const ClientFormView({super.key}) extends StatefulWidget {
  @override
  State<ClientFormView> createState() => _ClientFormViewState();
}

class _ClientFormViewState()
    extends State<ClientFormView>
    with
        ErrorHandlerStateMixin<ClientFormCubit, ClientFormView>,
        SignalHandlerStateMixin<ClientFormCubit, ClientFormSaved, ClientFormView> {
  @override
  void handleSignal(ClientFormSaved signal) {
    final l10n = context.l10n;
    // Replaces a pending "Cofnij" for a removed row, which saving has made final.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showWriteConfirmation(signal.created ? l10n.clientAdded : l10n.clientSaved);
    // A page already closing must not pop the one under it.
    if (ModalRoute.of(context)?.isCurrent ?? false) context.pop(signal.created ? signal.id : null);
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      appBar: BackAppBar(),
      body: ClientFormBody(),
    );
  }
}
