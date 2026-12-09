import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/settings/widgets/settings_data_section.dart';
import 'package:rewizyta/pages/settings/widgets/settings_offsets_section.dart';
import 'package:rewizyta/pages/settings/widgets/settings_planner_section.dart';
import 'package:rewizyta/pages/settings/widgets/settings_save_button.dart';
import 'package:rewizyta/pages/settings/widgets/settings_template_section.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The form, a spinner while the profile loads, or a note when it has not
/// reached the phone yet.
class const SettingsBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isLoading, hasProfile, fieldsVersion) = context.select<SettingsCubit, (bool, bool, int)>(
      (cubit) => (cubit.state.isLoading, cubit.state.hasProfile, cubit.state.fieldsVersion),
    );
    if (isLoading) return const Center(child: CircularProgressIndicator());
    if (!hasProfile) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: EmptyMessage(
          title: context.l10n.settingsMissingTitle,
          text: context.l10n.settingsMissingHint,
        ),
      );
    }
    // A new version rebuilds the text fields, which read their value once.
    return _Form(key: ValueKey(fieldsVersion));
  }
}

class const _Form({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        Text(context.l10n.moreSettings, style: context.textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.md),
        const SettingsDataSection(),
        const SettingsTemplateSection(),
        const SettingsOffsetsSection(),
        const SettingsPlannerSection(),
        const SettingsSaveButton(),
      ],
    );
  }
}
