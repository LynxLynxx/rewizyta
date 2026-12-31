import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// `onboardingPromoUse`: needs the internet and a typed code, and shows progress
/// while the code is being sent.
class const OnboardingPromoUseButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canRedeem, isSaving) = context.select<OnboardingCubit, (bool, bool)>(
      (cubit) => (cubit.state.canRedeem, cubit.state.isSaving),
    );
    return _UseButton(
      isSending: isSaving,
      onPressed: canRedeem ? () => unawaited(context.read<OnboardingCubit>().redeem()) : null,
    );
  }
}

class const _UseButton({
  required final bool isSending,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final label = context.l10n.onboardingPromoUse;
    return NeedsInternet(
      onPressed: onPressed,
      builder: (onPressed) => FilledButton(
        onPressed: onPressed,
        child: isSending
            ? Semantics(
                label: label,
                child: const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Text(label),
      ),
    );
  }
}
