import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Days before a due date the usual choices offer; an offset already saved
/// that is not among them is offered too, so it can be turned off.
const _usualOffsets = [30, 14, 7, 3, 1];

/// "KIEDY WYSYŁAĆ": which reminders go out, as chips to turn on and off.
class const SettingsOffsetsSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final offsets = context.select<SettingsCubit, List<int>>((cubit) => cubit.state.offsets);
    final l10n = context.l10n;
    final options = {..._usualOffsets, ...offsets}.toList()..sort((a, b) => b.compareTo(a));
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel(
            text: l10n.settingsWhen,
            color: context.colorScheme.onSurfaceVariant,
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          ),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final days in options)
                FilterChip(
                  key: ValueKey(days),
                  label: Text(l10n.settingsOffsetDays(days)),
                  selected: offsets.contains(days),
                  onSelected: (_) => context.read<SettingsCubit>().toggleOffset(days),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              l10n.settingsWhenHint,
              style: context.textTheme.bodySmall?.copyWith(color: context.appColors.text2),
            ),
          ),
        ],
      ),
    );
  }
}
