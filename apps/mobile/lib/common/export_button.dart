import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// An export button and, under it, what the file holds. Needs the internet, and
/// shows progress while the [AccountCubit] above runs an export.
class const ExportButton({
  super.key,
  required final String label,
  required final String lead,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isExporting = context.select<AccountCubit, bool>((cubit) => cubit.state.isExporting);
    return _ExportButton(
      label: label,
      lead: lead,
      isExporting: isExporting,
      onPressed: onPressed,
    );
  }
}

class const _ExportButton({
  required final String label,
  required final String lead,
  required final bool isExporting,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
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
                    label: label,
                    child: const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Text(label),
          ),
        ),
        Text(
          lead,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
