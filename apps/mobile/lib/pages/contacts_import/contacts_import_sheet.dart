import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/pages/contacts_import/widgets/contacts_import_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Import z kontaktów": a bottom sheet, not a route (`docs/APP_FLOW.md`).
class const ContactsImportSheet({super.key}) extends StatelessWidget {
  /// Completes with the number of clients added, or null when closed.
  static Future<int?> show(BuildContext context) {
    return showAppSheet<int>(context, builder: (context) => const ContactsImportSheet());
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<ContactsImportCubit>()..init(),
      child: const ContactsImportSheetView(),
    );
  }
}

@visibleForTesting
class const ContactsImportSheetView({super.key}) extends StatefulWidget {
  @override
  State<ContactsImportSheetView> createState() => _ContactsImportSheetViewState();
}

class _ContactsImportSheetViewState()
    extends State<ContactsImportSheetView>
    with
        ErrorHandlerStateMixin<ContactsImportCubit, ContactsImportSheetView>,
        SignalHandlerStateMixin<ContactsImportCubit, ContactsImported, ContactsImportSheetView> {
  @override
  void handleSignal(ContactsImported signal) {
    // A sheet already closing must not pop the page under it.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(signal.count);
  }

  @override
  Widget build(BuildContext context) => const ContactsImportBody();
}
