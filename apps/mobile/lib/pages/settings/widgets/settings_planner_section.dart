import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/settings/widgets/settings_home_field.dart';
import 'package:rewizyta/pages/settings/widgets/settings_text_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "PLAN DNIA": what the day planner counts with.
class const SettingsPlannerSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          text: l10n.settingsPlanner,
          color: context.colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        ),
        const SettingsHomeField(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: SettingsTextField(
                label: l10n.settingsWorkStart,
                limit: TextLimits.shortValue,
                hint: l10n.settingsTimeHint,
                valueOf: (state) => state.workStart,
                onChanged: (cubit, value) => cubit.update(workStart: value),
                keyboardType: TextInputType.datetime,
                isMono: true,
              ),
            ),
            Expanded(
              child: SettingsTextField(
                label: l10n.settingsWorkEnd,
                limit: TextLimits.shortValue,
                hint: l10n.settingsTimeHint,
                valueOf: (state) => state.workEnd,
                onChanged: (cubit, value) => cubit.update(workEnd: value),
                keyboardType: TextInputType.datetime,
                isMono: true,
              ),
            ),
          ],
        ),
        const _HoursError(),
        SettingsTextField(
          label: l10n.settingsSlotsPerDay,
          limit: TextLimits.shortValue,
          valueOf: (state) => state.slotsPerDay,
          onChanged: (cubit, value) => cubit.update(slotsPerDay: value),
          error: ProfileValidationError.slotsPerDayInvalid,
          keyboardType: TextInputType.number,
          isMono: true,
        ),
        SettingsTextField(
          label: l10n.settingsSlotMinutes,
          limit: TextLimits.shortValue,
          valueOf: (state) => state.slotMinutes,
          onChanged: (cubit, value) => cubit.update(slotMinutes: value),
          error: ProfileValidationError.slotMinutesInvalid,
          keyboardType: TextInputType.number,
          isMono: true,
        ),
        SettingsTextField(
          label: l10n.settingsTravelSpeed,
          limit: TextLimits.shortValue,
          valueOf: (state) => state.travelSpeed,
          onChanged: (cubit, value) => cubit.update(travelSpeed: value),
          error: ProfileValidationError.travelSpeedInvalid,
          keyboardType: TextInputType.number,
          isMono: true,
        ),
      ],
    );
  }
}

/// The verdict on the two hour fields together, under them.
class const _HoursError() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasError = context.select<SettingsCubit, bool>(
      (cubit) => cubit.state.error == ProfileValidationError.hoursInvalid,
    );
    if (!hasError) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        ProfileValidationError.hoursInvalid.localizedMessage(context),
        style: context.textTheme.bodySmall?.copyWith(color: context.colorScheme.error),
      ),
    );
  }
}
