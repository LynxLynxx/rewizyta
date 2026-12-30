import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_heading.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_source_choices.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Second step: where the clients come from.
class const OnboardingSourceStep({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        OnboardingHeading(text: l10n.onboardingSourceTitle),
        Text(
          l10n.onboardingSourceHint,
          style: context.textTheme.bodyLarge?.copyWith(
            fontSize: 16,
            color: context.appColors.text2,
          ),
        ),
        const OnboardingSourceChoices(),
      ],
    );
  }
}
