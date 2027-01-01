import 'package:flutter/widgets.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// The server's refusal of a promo code is state, shown under the field.
extension PromoRefusalX on PromoRefusal {
  String localizedMessage(BuildContext context) {
    final l10n = context.l10n;
    return switch (this) {
      PromoRefusal.unknownCode => l10n.promoUnknownCode,
      PromoRefusal.codeUsed => l10n.promoCodeUsed,
      PromoRefusal.unconfirmed => l10n.promoUnconfirmed,
      PromoRefusal.accountRedeemed => l10n.promoAccountRedeemed,
      PromoRefusal.rateLimited => l10n.promoRateLimited,
    };
  }
}
