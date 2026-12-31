import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The switch for automatic reminders, with the days they go out under it.
class const RemindersSwitch({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isOn, offsetsDays, isSaving) = context.select<RemindersCubit, (bool, List<int>?, bool)>(
      (cubit) => (
        cubit.state.settings?.isOn ?? false,
        cubit.state.settings?.offsetsDays,
        cubit.state.isSaving,
      ),
    );
    return _Switch(
      isOn: isOn,
      offsetsDays: offsetsDays ?? const [],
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
