import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_caller_result.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_heading.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The caller card: what it shows and what Android asks for.
class const OnboardingCallerStep({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final style = context.textTheme.bodyLarge?.copyWith(
      fontSize: 16,
      color: context.appColors.text2,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        OnboardingHeading(text: l10n.onboardingCallerTitle),
        Text(l10n.onboardingCallerHint, style: style),
        Text(l10n.onboardingCallerPermissions, style: style),
        const OnboardingCallerResult(),
      ],
    );
  }
}
