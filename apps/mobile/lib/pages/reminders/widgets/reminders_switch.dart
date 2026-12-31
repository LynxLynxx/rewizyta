import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The switch for automatic reminders, with the days they go out under it.
class const RemindersSwitch({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (settings, isSaving) = context
        .select<RemindersCubit, (RemindersSettingsViewModel?, bool)>(
          (cubit) => (cubit.state.settings, cubit.state.isSaving),
        );
    if (settings == null) return const SizedBox.shrink();
    return _Switch(
      isOn: settings.isOn,
      offsetsDays: settings.offsetsDays,
      onChanged: isSaving
          ? null
          : (value) => context.read<RemindersCubit>().setEnabled(enabled: value),
    );
  }
}

class const _Switch({
  required final bool isOn,
  required final List<int> offsetsDays,
  required final ValueChanged<bool>? onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final offsets = offsetsDays.map(l10n.settingsOffsetDays).join(', ');
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.remindersAuto),
      subtitle: Text('$offsets ${l10n.settingsWhenHint}'),
      value: isOn,
      onChanged: onChanged,
    );
  }
}
