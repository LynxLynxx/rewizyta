import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/visits/widgets/visit_form.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Zapisz wizytę": a bottom sheet, not a route (`docs/APP_FLOW.md`,
/// "Navigation"). With a [visitId] it edits that visit from the history and
/// can delete it; with an [appointmentId] (a stop on Dziś) the new visit
/// closes that booking.
class const VisitSheet({
  super.key,
  required final String clientId,
  final String? visitId,
  final String? appointmentId,
}) extends StatelessWidget {
  /// Completes with `true` after a delete, so the caller, whose cubit outlives
  /// the sheet, can offer the undo.
  static Future<bool?> show(
    BuildContext context, {
    required String clientId,
    String? visitId,
    String? appointmentId,
  }) {
    return showAppSheet<bool>(
      context,
      builder: (context) =>
          VisitSheet(clientId: clientId, visitId: visitId, appointmentId: appointmentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          Dependencies.instance.get<VisitFormCubit>()
            ..init(clientId, visitId: visitId, appointmentId: appointmentId),
      child: const VisitSheetView(),
    );
  }
}

@visibleForTesting
class const VisitSheetView({super.key}) extends StatefulWidget {
  @override
  State<VisitSheetView> createState() => _VisitSheetViewState();
}

class _VisitSheetViewState()
    extends State<VisitSheetView>
    with
        ErrorHandlerStateMixin<VisitFormCubit, VisitSheetView>,
        SignalHandlerStateMixin<VisitFormCubit, VisitFormSignal, VisitSheetView> {
  @override
  void handleSignal(VisitFormSignal signal) {
    // A sheet already closing must not pop the page under it.
    switch (signal) {
      case VisitFormSignal.saved:
        ScaffoldMessenger.of(context).showWriteConfirmation(context.l10n.visitSaved);
        if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
      case VisitFormSignal.deleted:
        if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardInset(
      child: BlocSelector<VisitFormCubit, VisitFormState, bool>(
        selector: (state) => state.isLoading,
        builder: (context, isLoading) => isLoading
            ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
            : const VisitForm(),
      ),
    );
  }
}
