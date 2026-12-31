import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The question, and what the deletion removes.
class const DeleteAccountIntro({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.accountDeleteQuestion, style: context.textTheme.headlineSmall),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: context.colorScheme.errorContainer,
            borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              l10n.accountDeleteWarning,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
