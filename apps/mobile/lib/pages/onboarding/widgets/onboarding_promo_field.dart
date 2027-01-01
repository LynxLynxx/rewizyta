import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The promo code, with the server's refusal under it. Read-only while the code
/// is being sent, so the answer is about what the field shows.
class const OnboardingPromoField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (refusal, isSaving) = context.select<OnboardingCubit, (PromoRefusal?, bool)>(
      (cubit) => (
        switch (cubit.state.promo) {
          PromoRefused(:final refusal) => refusal,
          PromoTyping() || PromoRedeemed() => null,
        },
        cubit.state.isSaving,
      ),
    );
    return OnboardingProfileField(
      label: context.l10n.onboardingPromoCode,
      limit: TextLimits.promoCode,
      hint: context.l10n.onboardingPromoCodeHint,
      valueOf: (state) => state.promoCode,
      onChanged: (cubit, value) => cubit.update(promoCode: value),
      errorText: refusal?.localizedMessage(context),
      textCapitalization: TextCapitalization.characters,
      readOnly: isSaving,
      isMono: true,
      isVerbatim: true,
    );
  }
}
