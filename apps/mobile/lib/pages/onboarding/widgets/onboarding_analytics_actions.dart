import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_action_bar.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The two answers, alike so that neither is suggested, over `onboardingSkip`.
/// All disabled while the answer is stored.
class const OnboardingAnalyticsActions({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isSaving = context.select<OnboardingCubit, bool>((cubit) => cubit.state.isSaving);
    return _AnalyticsActions(
      onAnswer: isSaving
          ? null
          : (granted) =>
                unawaited(context.read<OnboardingCubit>().answerAnalytics(granted: granted)),
      onSkip: isSaving ? null : () => context.read<OnboardingCubit>().next(),
    );
  }
}

class const _AnalyticsActions({
  required final ValueChanged<bool>? onAnswer,
  required final VoidCallback? onSkip,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OnboardingActionBar(
      primary: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          OutlinedButton(
            onPressed: onAnswer == null ? null : () => onAnswer!(true),
            child: Text(l10n.onboardingAnalyticsAgree),
          ),
          OutlinedButton(
            onPressed: onAnswer == null ? null : () => onAnswer!(false),
            child: Text(l10n.onboardingAnalyticsRefuse),
          ),
        ],
      ),
      secondaryLabel: l10n.onboardingSkip,
      onSecondary: onSkip,
    );
  }
}
