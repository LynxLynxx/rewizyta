import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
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
        _ProfileField(
          label: l10n.settingsBusinessName,
          hint: l10n.settingsBusinessNameHint,
          valueOf: (state) => state.businessName,
          onChanged: (cubit, value) => cubit.update(businessName: value),
          textCapitalization: TextCapitalization.sentences,
        ),
        _ProfileField(
          label: l10n.settingsOwnerName,
          valueOf: (state) => state.ownerName,
          onChanged: (cubit, value) => cubit.update(ownerName: value),
          textCapitalization: TextCapitalization.words,
        ),
        const _PhoneField(),
      ],
    );
  }
}

class const _PhoneField() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final error = context.select<OnboardingCubit, ProfileValidationError?>(
      (cubit) => cubit.state.error,
    );
    return _ProfileField(
      label: context.l10n.settingsPhone,
      hint: context.l10n.clientFormPhoneHint,
      valueOf: (state) => state.phone,
      onChanged: (cubit, value) => cubit.update(phone: value),
      errorText: error?.localizedMessage(context),
      keyboardType: TextInputType.phone,
      isMono: true,
    );
  }
}

class const _ProfileField({
  required final String label,
  required final String Function(OnboardingState state) valueOf,
  required final void Function(OnboardingCubit cubit, String value) onChanged,
  final String? hint,
  final String? errorText,
  final TextInputType? keyboardType,
  final TextCapitalization textCapitalization = TextCapitalization.none,
  final bool isMono = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LabeledField(
      label: label,
      child: TextFormField(
        // Read once: selecting it would rebuild per keystroke.
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: valueOf(context.read<OnboardingCubit>().state),
        onChanged: (value) => onChanged(context.read<OnboardingCubit>(), value),
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: TextInputAction.next,
        style: isMono ? context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono) : null,
        decoration: InputDecoration(hintText: hint, errorText: errorText),
      ),
    );
  }
}
