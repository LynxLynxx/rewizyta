import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/onboarding/widgets/onboarding_profile_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The phone, with the verdict of the last save under it.
class const OnboardingPhoneField({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final error = context.select<OnboardingCubit, ProfileValidationError?>(
      (cubit) => cubit.state.error,
    );
    return OnboardingProfileField(
      label: context.l10n.settingsPhone,
      limit: TextLimits.phone,
      hint: context.l10n.clientFormPhoneHint,
      valueOf: (state) => state.phone,
      onChanged: (cubit, value) => cubit.update(phone: value),
      errorText: error?.localizedMessage(context),
      keyboardType: TextInputType.phone,
      isMono: true,
    );
  }
}
