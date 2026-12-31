import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_promo_use_button.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_tap_guard.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The bar under the scrolling content: the step's primary button over
/// `onboardingSkip` or `back`.
class const OnboardingActions({super.key, required final VoidCallback onStart})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, canSubmit, isSaving, isRedeemed) = context
        .select<OnboardingCubit, (OnboardingStep, bool, bool, bool)>(
          (cubit) => (
            cubit.state.step,
            cubit.state.canSubmit,
            cubit.state.isSaving,
            cubit.state.promo is PromoRedeemed,
          ),
        );
    final l10n = context.l10n;
    return OnboardingTapGuard(
      buttons: (step, isRedeemed),
      child: switch (step) {
        OnboardingStep.profile => _Actions(
          primary: FilledButton(
            onPressed: canSubmit ? () => unawaited(context.read<OnboardingCubit>().submit()) : null,
            child: Text(l10n.onboardingNext),
          ),
          secondaryLabel: l10n.onboardingSkip,
          onSecondary: isSaving ? null : () => unawaited(context.read<OnboardingCubit>().skip()),
        ),
        OnboardingStep.promo when isRedeemed => _Actions(
          primary: FilledButton(
            onPressed: () => context.read<OnboardingCubit>().next(),
            child: Text(l10n.onboardingNext),
          ),
          secondaryLabel: l10n.back,
          onSecondary: () => context.read<OnboardingCubit>().back(),
        ),
        OnboardingStep.promo => _Actions(
          primary: const OnboardingPromoUseButton(),
          secondaryLabel: l10n.onboardingSkip,
          onSecondary: isSaving ? null : () => context.read<OnboardingCubit>().next(),
        ),
        OnboardingStep.source => _Actions(
          primary: FilledButton(onPressed: onStart, child: Text(l10n.onboardingStart)),
          secondaryLabel: l10n.back,
          onSecondary: () => context.read<OnboardingCubit>().back(),
        ),
      },
    );
  }
}

class const _Actions({
  required final Widget primary,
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
              primary,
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
