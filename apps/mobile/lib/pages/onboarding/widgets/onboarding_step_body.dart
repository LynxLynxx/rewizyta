import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_analytics_step.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_caller_step.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_step.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_promo_step.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_source_step.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The scrolling content of the current step.
class const OnboardingStepBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final step = context.select<OnboardingCubit, OnboardingStep>((cubit) => cubit.state.step);
    return SingleChildScrollView(
      // A step starts at its top, not where the other one was scrolled to.
      key: ValueKey(step),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: switch (step) {
        OnboardingStep.profile => const OnboardingProfileStep(),
        OnboardingStep.promo => const OnboardingPromoStep(),
        OnboardingStep.callerCard => const OnboardingCallerStep(),
        OnboardingStep.analytics => const OnboardingAnalyticsStep(),
        OnboardingStep.source => const OnboardingSourceStep(),
      },
    );
  }
}
