import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_action_bar.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_analytics_actions.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_caller_actions.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_promo_use_button.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_tap_guard.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The bar under the scrolling content: the step's primary button, or the two
/// answers about analytics, over `onboardingSkip` or `back`.
class const OnboardingActions({super.key, required final VoidCallback onStart})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, canSubmit, isBusy, isRedeemed) = context
        .select<OnboardingCubit, (OnboardingStep, bool, bool, bool)>(
          (cubit) => (
            cubit.state.step,
            cubit.state.canSubmit,
            cubit.state.isLoading || cubit.state.isSaving,
            cubit.state.promo is PromoRedeemed,
          ),
        );
    // On the caller step the buttons change when the role is given or taken away.
    final hasRole = context.select<OnboardingCubit, bool>(
      (cubit) =>
          cubit.state.step == OnboardingStep.callerCard &&
          cubit.state.callerCardAccess != CallerCardAccess.off,
    );
    final l10n = context.l10n;
    return OnboardingTapGuard(
      buttons: (step, isRedeemed, hasRole),
      child: switch (step) {
        OnboardingStep.profile => OnboardingActionBar(
          primary: FilledButton(
            onPressed: canSubmit ? () => unawaited(context.read<OnboardingCubit>().submit()) : null,
            child: Text(l10n.onboardingNext),
          ),
          secondaryLabel: l10n.onboardingSkip,
          onSecondary: isBusy ? null : () => unawaited(context.read<OnboardingCubit>().skip()),
        ),
        OnboardingStep.promo when isRedeemed => OnboardingActionBar(
          primary: FilledButton(
            onPressed: () => context.read<OnboardingCubit>().next(),
            child: Text(l10n.onboardingNext),
          ),
          secondaryLabel: l10n.back,
          onSecondary: () => context.read<OnboardingCubit>().back(),
        ),
        OnboardingStep.promo => OnboardingActionBar(
          primary: const OnboardingPromoUseButton(),
          secondaryLabel: l10n.onboardingSkip,
          onSecondary: isBusy ? null : () => context.read<OnboardingCubit>().next(),
        ),
        OnboardingStep.callerCard => const OnboardingCallerActions(),
        OnboardingStep.analytics => const OnboardingAnalyticsActions(),
        OnboardingStep.source => OnboardingActionBar(
          primary: FilledButton(onPressed: onStart, child: Text(l10n.onboardingStart)),
          secondaryLabel: l10n.back,
          onSecondary: () => context.read<OnboardingCubit>().back(),
        ),
      },
    );
  }
}
