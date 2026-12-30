import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/catalog/widgets/service_type_form_fields.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A service type's name, cycle, default price and archive, or a new one under
/// [tradeId]. A bottom sheet over the tab bar.
class const ServiceTypeSheet({
  super.key,
  required final String tradeId,
  final ServiceTypeViewModel? type,
}) extends StatelessWidget {
  static Future<void> show(
    BuildContext context, {
    required String tradeId,
    ServiceTypeViewModel? type,
  }) {
    return showAppSheet<void>(
      context,
      builder: (context) => ServiceTypeSheet(tradeId: tradeId, type: type),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          Dependencies.instance.get<ServiceTypeFormCubit>()..init(tradeId: tradeId, type: type),
      child: const ServiceTypeSheetView(),
    );
  }
}

@visibleForTesting
class const ServiceTypeSheetView({super.key}) extends StatefulWidget {
  @override
  State<ServiceTypeSheetView> createState() => _ServiceTypeSheetViewState();
}

class _ServiceTypeSheetViewState()
    extends State<ServiceTypeSheetView>
    with
        ErrorHandlerStateMixin<ServiceTypeFormCubit, ServiceTypeSheetView>,
        SignalHandlerStateMixin<ServiceTypeFormCubit, ServiceTypeFormSignal, ServiceTypeSheetView> {
  @override
  void handleSignal(ServiceTypeFormSignal signal) {
    switch (signal) {
      case ServiceTypeFormSignal.saved:
        ScaffoldMessenger.of(context).showWriteConfirmation(context.l10n.catalogSaved);
        // A sheet already closing must not pop the page under it.
        if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return const KeyboardInset(
      child: AppSheetBody(
        children: [
          ServiceTypeFormTitle(),
          SizedBox(height: AppSpacing.md),
          ServiceTypeNameField(),
          ServiceTypeCycleField(),
          ServiceTypePriceField(),
          ServiceTypeArchiveSwitch(),
          SizedBox(height: AppSpacing.md),
          ServiceTypeSaveButton(),
        ],
      ),
    );
  }
}
