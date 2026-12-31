import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_heading.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The question about usage statistics: what is sent and where to change the answer.
class const OnboardingAnalyticsStep({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        OnboardingHeading(text: l10n.onboardingAnalyticsTitle),
        Text(
          l10n.onboardingAnalyticsHint,
          style: context.textTheme.bodyLarge?.copyWith(
            fontSize: 16,
            color: context.appColors.text2,
          ),
        ),
      ],
    );
  }
}
