import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Save, and for a stored visit delete.
class const VisitFormButtons({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSave, isEditing, isSaving) = context.select<VisitFormCubit, (bool, bool, bool)>(
      (cubit) => (cubit.state.canSave, cubit.state.isEditing, cubit.state.isSaving),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: canSave ? () => context.read<VisitFormCubit>().save() : null,
          child: Text(context.l10n.visitSave),
        ),
        if (isEditing) ...[
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.colorScheme.error),
            onPressed: isSaving ? null : () => context.read<VisitFormCubit>().delete(),
            child: Text(context.l10n.visitDelete),
          ),
        ],
      ],
    );
  }
}
