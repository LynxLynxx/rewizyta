import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/due/widgets/due_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Terminy: who is overdue or due within 60 days.
class const DuePage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<DueCubit>()..init(),
      child: const DueView(),
    );
  }
}

@visibleForTesting
class const DueView({super.key}) extends StatefulWidget {
  @override
  State<DueView> createState() => _DueViewState();
}

class _DueViewState() extends State<DueView> with ErrorHandlerStateMixin<DueCubit, DueView> {
  Future<void> _openClient(String id) {
    final cubit = context.read<DueCubit>();
    return openClientCard(context, id, onUndo: () => cubit.restoreClient(id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.dueTitle)),
      body: DueBody(onOpenClient: _openClient),
    );
  }
}
