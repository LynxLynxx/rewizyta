import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_phone_field.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Between the heading and the trades: who the reminders come from. Without a
/// profile on the phone it is only the gap.
class const OnboardingProfileFields({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasProfile = context.select<OnboardingCubit, bool>((cubit) => cubit.state.hasProfile);
    return hasProfile ? const _ProfileFields() : const SizedBox(height: AppSpacing.lg);
  }
}

class const _ProfileFields() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(
          l10n.onboardingProfileHint,
          style: context.textTheme.bodyLarge?.copyWith(
            fontSize: 16,
            color: context.appColors.text2,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        OnboardingProfileField(
          label: l10n.settingsBusinessName,
          limit: TextLimits.name,
          hint: l10n.settingsBusinessNameHint,
          valueOf: (state) => state.businessName,
          onChanged: (cubit, value) => cubit.update(businessName: value),
          textCapitalization: TextCapitalization.sentences,
        ),
        OnboardingProfileField(
          label: l10n.settingsOwnerName,
          limit: TextLimits.name,
          valueOf: (state) => state.ownerName,
          onChanged: (cubit, value) => cubit.update(ownerName: value),
          textCapitalization: TextCapitalization.words,
        ),
        const OnboardingPhoneField(),
      ],
    );
  }
}
