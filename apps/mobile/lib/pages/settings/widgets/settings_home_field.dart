import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/settings/widgets/settings_home_address_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Skąd wyruszasz": the home the day's route starts and ends at. The typed
/// address is looked up by "Ustaw" and dropped; only the coordinates are kept,
/// so a set home shows as a line, not as its address.
class const SettingsHomeField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (hasHome, canLocate, isLocating) = context.select<SettingsCubit, (bool, bool, bool)>(
      (cubit) => (
        cubit.state.home != null,
        cubit.state.canLocateHome,
        cubit.state.isLocatingHome,
      ),
    );
    return _HomeField(
      hasHome: hasHome,
      canLocate: canLocate,
      isLocating: isLocating,
      onLocate: () => context.read<SettingsCubit>().locateHome(),
      onClear: () => context.read<SettingsCubit>().clearHome(),
    );
  }
}

class const _HomeField({
  required final bool hasHome,
  required final bool canLocate,
  required final bool isLocating,
  required final VoidCallback onLocate,
  required final VoidCallback onClear,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SettingsHomeAddressField(),
        // Read aloud when it changes, so a lookup's result is heard.
        Semantics(
          liveRegion: true,
          child: Text(
            hasHome ? l10n.settingsHomeSet : l10n.settingsHomeUnset,
            style: context.textTheme.bodySmall?.copyWith(color: context.appColors.text2),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Outside the field's merged semantics, so each button is its own
        // node; expanded, since the theme's buttons take the full width.
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: canLocate ? onLocate : null,
                  child: isLocating
                      ? Semantics(
                          liveRegion: true,
                          label: l10n.settingsHomeLocating,
                          child: const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : Text(l10n.settingsHomeLocate),
                ),
              ),
              if (hasHome)
                Expanded(
                  child: TextButton(
                    onPressed: isLocating ? null : onClear,
                    child: Text(l10n.settingsHomeClear),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
