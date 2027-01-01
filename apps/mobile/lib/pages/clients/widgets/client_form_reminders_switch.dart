import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Automatic reminders for this client.
class const ClientFormRemindersSwitch({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final enabled = context.select<ClientFormCubit, bool>((cubit) => cubit.state.remindersEnabled);
    return _RemindersSwitch(
      enabled: enabled,
      onChanged: (value) => context.read<ClientFormCubit>().update(remindersEnabled: value),
    );
  }
}

class const _RemindersSwitch({
  required final bool enabled,
  required final ValueChanged<bool> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The gap the labelled fields leave under themselves.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.clientFormReminders),
        subtitle: Text(l10n.clientFormRemindersHint),
        value: enabled,
        onChanged: onChanged,
      ),
    );
  }
}
