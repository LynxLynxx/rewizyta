import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_heading.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_fields.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_trade_chips.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// First step: business details and trades.
class const OnboardingProfileStep({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OnboardingHeading(text: l10n.onboardingTitle),
        const OnboardingProfileFields(),
        FieldLabel(label: l10n.onboardingTrades),
        const OnboardingTradeChips(),
      ],
    );
  }
}
