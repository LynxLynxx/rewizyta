import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A card per source of clients; exactly one is selected.
class const OnboardingSourceChoices({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final source = context.select<OnboardingCubit, OnboardingSource>(
      (cubit) => cubit.state.source,
    );
    return _Choices(
      selected: source,
      onSelected: (value) => context.read<OnboardingCubit>().selectSource(value),
    );
  }
}

class const _Choices({
  required final OnboardingSource selected,
  required final ValueChanged<OnboardingSource> onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        for (final source in OnboardingSource.values)
          _Choice(
            label: switch (source) {
              OnboardingSource.contacts => l10n.onboardingSourceContacts,
              OnboardingSource.manual => l10n.onboardingSourceManual,
            },
            hint: switch (source) {
              OnboardingSource.contacts => l10n.onboardingSourceContactsHint,
              OnboardingSource.manual => l10n.onboardingSourceManualHint,
            },
            selected: source == selected,
            onTap: () => onSelected(source),
          ),
      ],
    );
  }
}

class const _Choice({
  required final String label,
  required final String hint,
  required final bool selected,
  required final VoidCallback onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    // One node, so a screen reader says the label, the hint and the state.
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? context.appColors.selectedBackground : colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              // A minimum, not a height, so large text still fits.
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: context.textTheme.titleMedium),
                    Text(
                      hint,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
