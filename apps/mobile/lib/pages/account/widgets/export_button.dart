import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The export button and what the file holds. Needs the internet, and shows
/// progress while an export runs.
class const ExportButton({super.key, required final VoidCallback onPressed})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isExporting = context.select<AccountCubit, bool>((cubit) => cubit.state.isExporting);
    return _ExportButton(isExporting: isExporting, onPressed: onPressed);
  }
}

class const _ExportButton({
  required final bool isExporting,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        NeedsInternet(
          onPressed: isExporting ? null : onPressed,
          builder: (onPressed) => FilledButton.tonal(
            onPressed: onPressed,
            child: isExporting
                ? Semantics(
                    label: l10n.accountExport,
                    child: const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Text(l10n.accountExport),
          ),
        ),
        Text(
          l10n.accountExportLead,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
