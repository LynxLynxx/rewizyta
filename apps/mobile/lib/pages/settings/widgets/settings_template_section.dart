import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/settings/widgets/settings_text_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "SZABLON SMS": the text, the placeholders to drop into it and what a client
/// will read.
class const SettingsTemplateSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsTextField(
          label: l10n.settingsTemplate,
          valueOf: (state) => state.template,
          onChanged: (cubit, value) => cubit.update(template: value),
          error: ProfileValidationError.templateInvalid,
          keyboardType: TextInputType.multiline,
          maxLines: 5,
        ),
        _Placeholders(
          label: l10n.settingsInsert,
          onInsert: (placeholder) => context.read<SettingsCubit>().addPlaceholder(placeholder),
        ),
        const _Preview(),
      ],
    );
  }
}

class const _Placeholders({
  required final String label,
  required final void Function(String placeholder) onInsert,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: context.textTheme.labelMedium),
          for (final placeholder in smsPlaceholders)
            ActionChip(
              key: ValueKey(placeholder),
              label: Text('{$placeholder}'),
              onPressed: () => onInsert(placeholder),
            ),
        ],
      ),
    );
  }
}

/// The template as a client reads it, with the length it costs.
class const _Preview() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (template, business, phone) = context.select<SettingsCubit, (String, String, String)>(
      (cubit) => (cubit.state.template, cubit.state.businessName, cubit.state.phone),
    );
    final l10n = context.l10n;
    final length = SmsLength.of(template);
    final text = smsPreview(l10n, template, business: business, phone: phone);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              Text(l10n.settingsPreview, style: context.textTheme.labelMedium),
              Text(text),
              Text(
                l10n.settingsSmsCount(length.characters, length.segments),
                style: context.textTheme.bodySmall?.copyWith(color: context.appColors.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
