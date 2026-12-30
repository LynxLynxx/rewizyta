import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/settings/widgets/settings_body.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Ustawienia: the account's profile, as one form.
class const SettingsPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<SettingsCubit>()..init(),
      child: const SettingsView(),
    );
  }
}

@visibleForTesting
class const SettingsView({super.key}) extends StatefulWidget {
  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState()
    extends State<SettingsView>
    with
        ErrorHandlerStateMixin<SettingsCubit, SettingsView>,
        SignalHandlerStateMixin<SettingsCubit, SettingsSignal, SettingsView> {
  @override
  void handleSignal(SettingsSignal signal) {
    switch (signal) {
      case SettingsSignal.saved:
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showWriteConfirmation(context.l10n.clientSaved);
        // A page already closing must not pop the one under it.
        if (ModalRoute.of(context)?.isCurrent ?? false) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(appBar: BackAppBar(), body: SettingsBody());
  }
}
