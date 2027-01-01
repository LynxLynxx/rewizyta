import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/settings/widgets/settings_text_field.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "TWOJE DANE": the business, the owner and the phone clients are given.
class const SettingsDataSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          text: l10n.settingsYourData,
          color: context.colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        ),
        SettingsTextField(
          label: l10n.settingsBusinessName,
          limit: TextLimits.name,
          hint: l10n.settingsBusinessNameHint,
          valueOf: (state) => state.businessName,
          onChanged: (cubit, value) => cubit.update(businessName: value),
          textCapitalization: TextCapitalization.sentences,
        ),
        SettingsTextField(
          label: l10n.settingsOwnerName,
          limit: TextLimits.name,
          valueOf: (state) => state.ownerName,
          onChanged: (cubit, value) => cubit.update(ownerName: value),
          textCapitalization: TextCapitalization.words,
        ),
        SettingsTextField(
          label: l10n.settingsPhone,
          limit: TextLimits.phone,
          hint: l10n.clientFormPhoneHint,
          valueOf: (state) => state.phone,
          onChanged: (cubit, value) => cubit.update(phone: value),
          error: ProfileValidationError.phoneInvalid,
          keyboardType: TextInputType.phone,
          isMono: true,
        ),
      ],
    );
  }
}
