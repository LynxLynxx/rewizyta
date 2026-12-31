import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/reminders/widgets/reminders_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The SMS reminders screen: the switch for automatic reminders, whether they go out,
/// what the client reads and who gets one.
class const RemindersPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<RemindersCubit>()..init(),
      child: const RemindersView(),
    );
  }
}

@visibleForTesting
class const RemindersView({super.key}) extends StatefulWidget {
  @override
  State<RemindersView> createState() => _RemindersViewState();
}

class _RemindersViewState()
    extends State<RemindersView>
    with ErrorHandlerStateMixin<RemindersCubit, RemindersView> {
  Future<void> _openClient(String id) {
    final cubit = context.read<RemindersCubit>();
    return openClientCard(context, id, onUndo: () => cubit.restoreClient(id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const BackAppBar(),
      body: RemindersBody(onOpenClient: _openClient),
    );
  }
}
