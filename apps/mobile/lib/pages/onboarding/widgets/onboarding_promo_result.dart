import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_promo_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The code field, replaced by the paid-until date once the code is redeemed.
class const OnboardingPromoResult({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final paidUntil = context.select<OnboardingCubit, DateTime?>(
      (cubit) => switch (cubit.state.promo) {
        PromoRedeemed(:final paidUntil) => paidUntil,
        PromoTyping() || PromoRefused() => null,
      },
    );
    if (paidUntil == null) return const OnboardingPromoField();
    return _Done(date: formatDate(paidUntil));
  }
}

class const _Done({required final String date}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // Read out when it takes the field's place.
    return Semantics(
      liveRegion: true,
      child: Text(context.l10n.onboardingPromoDone(date), style: context.textTheme.titleMedium),
    );
  }
}
