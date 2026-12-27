import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The bar under the scrolling content: "Zaczynamy" and "Pomiń".
class const OnboardingActions({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSubmit, isSaving) = context.select<OnboardingCubit, (bool, bool)>(
      (cubit) => (cubit.state.canSubmit, cubit.state.isSaving),
    );
    return _Actions(
      onStart: canSubmit ? () => unawaited(context.read<OnboardingCubit>().submit()) : null,
      onSkip: isSaving ? null : () => unawaited(context.read<OnboardingCubit>().skip()),
    );
  }
}

class const _Actions({
  required final VoidCallback? onStart,
  required final VoidCallback? onSkip,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(onPressed: onStart, child: Text(l10n.onboardingStart)),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: onSkip,
                child: Text(
                  l10n.onboardingSkip,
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
