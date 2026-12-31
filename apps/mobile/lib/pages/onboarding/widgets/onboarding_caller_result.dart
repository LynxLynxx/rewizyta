import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_tap_guard.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// What became of the request for the card, with the way to change it. Nothing
/// before the first request.
class const OnboardingCallerResult({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (access, isRefused, isSaving) = context
        .select<OnboardingCubit, (CallerCardAccess, bool, bool)>(
          (cubit) => (
            cubit.state.callerCardAccess,
            cubit.state.callerCardRefused,
            cubit.state.isSaving,
          ),
        );
    final l10n = context.l10n;
    final cubit = context.read<OnboardingCubit>;
    final (String? text, String? label, VoidCallback? onPressed) = switch (access) {
      CallerCardAccess.off when isRefused => (
        l10n.onboardingCallerRefused,
        l10n.onboardingCallerSettings,
        () => unawaited(cubit().openCallerCardSettings()),
      ),
      CallerCardAccess.withoutContacts => (
        l10n.onboardingCallerNoContacts,
        l10n.onboardingCallerContacts,
        () => unawaited(cubit().requestCallerCard()),
      ),
      CallerCardAccess.on => (
        l10n.onboardingCallerOn,
        l10n.onboardingCallerSettings,
        () => unawaited(cubit().openCallerCardSettings()),
      ),
      CallerCardAccess.off || CallerCardAccess.unsupported => (null, null, null),
    };
    // The button changes what it does in place: a second tap meant for the old one is swallowed.
    return OnboardingTapGuard(
      buttons: access,
      child: _Result(text: text, buttonLabel: label, onPressed: isSaving ? null : onPressed),
    );
  }
}

class const _Result({
  required final String? text,
  required final String? buttonLabel,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final text = this.text;
    final buttonLabel = this.buttonLabel;
    if (text == null || buttonLabel == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        // Read out when it appears or changes.
        Semantics(
          liveRegion: true,
          child: Text(text, style: context.textTheme.titleMedium),
        ),
        OutlinedButton(onPressed: onPressed, child: Text(buttonLabel)),
      ],
    );
  }
}
