import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A reminder as a client reads it, with the length it costs and a warning when
/// it needs too many SMS to be sent.
class const SmsPreviewCard({super.key, required final SmsPreviewViewModel preview})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(l10n.settingsPreview, style: textTheme.labelMedium),
            Text(preview.text),
            Text(
              l10n.settingsSmsCount(preview.characters, preview.segments),
              style: textTheme.bodySmall?.copyWith(color: context.appColors.text2),
            ),
            if (preview.isTooLong)
              Text(
                l10n.smsTooLong(SmsPreviewViewModel.maxSegments),
                style: textTheme.bodySmall?.copyWith(color: context.appColors.overdueForeground),
              ),
          ],
        ),
      ),
    );
  }
}
