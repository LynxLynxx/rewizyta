import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// One line on whether the reminders go out.
class const RemindersStatusLine({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final settings = context.select<RemindersCubit, RemindersSettingsViewModel?>(
      (cubit) => cubit.state.settings,
    );
    if (settings == null) return const SizedBox.shrink();
    return _Line(
      status: settings.status,
      paidUntil: settings.paidUntil,
      isBusinessNameMissing: settings.isBusinessNameMissing,
      isPhoneMissing: settings.isPhoneMissing,
    );
  }
}

class const _Line({
  required final RemindersStatus status,
  required final DateTime? paidUntil,
  required final bool isBusinessNameMissing,
  required final bool isPhoneMissing,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Text(switch (status) {
      // Active only with a paid period.
      RemindersStatus.active => l10n.remindersActiveUntil(formatDate(paidUntil!)),
      RemindersStatus.off => l10n.remindersOff,
      RemindersStatus.missingDetails => l10n.remindersMissing(
        [
          if (isBusinessNameMissing) l10n.settingsBusinessName,
          if (isPhoneMissing) l10n.settingsPhone,
        ].join(', '),
      ),
      RemindersStatus.periodEnded => l10n.remindersPeriodEnded,
    });
  }
}
