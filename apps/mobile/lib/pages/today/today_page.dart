import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/today/widgets/today_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// Dziś: the start screen, the selected day's stops in route order.
class const TodayPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<TodayCubit>()..init(),
      child: const TodayView(),
    );
  }
}

@visibleForTesting
class const TodayView({super.key}) extends StatefulWidget {
  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState()
    extends State<TodayView>
    with
        ErrorHandlerStateMixin<TodayCubit, TodayView>,
        SignalHandlerStateMixin<TodayCubit, TodaySignal, TodayView> {
  /// Back from the background after midnight, Dziś moves to the new today.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: context.read<TodayCubit>().refreshDay);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void handleSignal(TodaySignal signal) {
    final l10n = context.l10n;
    final cubit = context.read<TodayCubit>();
    final messenger = ScaffoldMessenger.of(context);
    switch (signal) {
      case RouteOptimised():
        messenger.showWriteConfirmation(l10n.todayRouteOptimised);
      case NoShowMarked(:final appointmentId):
        messenger.showWriteConfirmation(
          l10n.todayNoShowMarked,
          onUndo: () => cubit.undoNoShow(appointmentId),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.todayTitle)),
      body: const TodayBody(),
    );
  }
}
