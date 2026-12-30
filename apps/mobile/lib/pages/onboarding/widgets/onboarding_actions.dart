import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_tap_guard.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The bar under the scrolling content: `onboardingNext` and `onboardingSkip` on the
/// first step, `onboardingStart` and `back` on the second.
class const OnboardingActions({super.key, required final VoidCallback onStart})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, canSubmit, isSaving) = context
        .select<OnboardingCubit, (OnboardingStep, bool, bool)>(
          (cubit) => (cubit.state.step, cubit.state.canSubmit, cubit.state.isSaving),
        );
    final l10n = context.l10n;
    return OnboardingTapGuard(
      step: step,
      child: switch (step) {
        OnboardingStep.profile => _Actions(
          primaryLabel: l10n.onboardingNext,
          onPrimary: canSubmit ? () => unawaited(context.read<OnboardingCubit>().submit()) : null,
          secondaryLabel: l10n.onboardingSkip,
          onSecondary: isSaving ? null : () => unawaited(context.read<OnboardingCubit>().skip()),
        ),
        OnboardingStep.source => _Actions(
          primaryLabel: l10n.onboardingStart,
          onPrimary: onStart,
          secondaryLabel: l10n.back,
          onSecondary: () => context.read<OnboardingCubit>().back(),
        ),
      },
    );
  }
}

class const _Actions({
  required final String primaryLabel,
  required final VoidCallback? onPrimary,
  required final String secondaryLabel,
  required final VoidCallback? onSecondary,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
              TextButton(
                onPressed: onSecondary,
                child: Text(
                  secondaryLabel,
                  style: const TextStyle(decoration: TextDecoration.underline),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
