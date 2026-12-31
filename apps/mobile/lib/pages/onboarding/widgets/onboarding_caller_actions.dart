import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_action_bar.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The buttons of the caller card step: the card is asked for until the app has
/// the role. Disabled while a dialog is open.
class const OnboardingCallerActions({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isOff, isSaving) = context.select<OnboardingCubit, (bool, bool)>(
      (cubit) => (cubit.state.callerCardAccess == CallerCardAccess.off, cubit.state.isSaving),
    );
    final l10n = context.l10n;
    return _CallerActions(
      primaryLabel: isOff ? l10n.onboardingCallerEnable : l10n.onboardingNext,
      secondaryLabel: isOff ? l10n.onboardingSkip : l10n.back,
      onPrimary: isSaving
          ? null
          : isOff
          ? () => unawaited(context.read<OnboardingCubit>().requestCallerCard())
          : () => context.read<OnboardingCubit>().next(),
      onSecondary: isSaving
          ? null
          : isOff
          ? () => context.read<OnboardingCubit>().next()
          : () => context.read<OnboardingCubit>().back(),
    );
  }
}

class const _CallerActions({
  required final String primaryLabel,
  required final String secondaryLabel,
  required final VoidCallback? onPrimary,
  required final VoidCallback? onSecondary,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => OnboardingActionBar(
    primary: FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
    secondaryLabel: secondaryLabel,
    onSecondary: onSecondary,
  );
}
