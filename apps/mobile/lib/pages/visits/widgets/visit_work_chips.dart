import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Wykonane": a chip per piece of the client's equipment.
class const VisitWorkChips({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (equipment, ticked) = context
        .select<VisitFormCubit, (List<ClientEquipmentViewModel>, Set<String>)>(
          (cubit) => (cubit.state.equipment, cubit.state.ticked),
        );
    if (equipment.isEmpty) return const SizedBox.shrink();
    return _WorkChips(
      equipment: equipment,
      ticked: ticked,
      onToggle: (id) => context.read<VisitFormCubit>().toggle(id),
    );
  }
}

class const _WorkChips({
  required final List<ClientEquipmentViewModel> equipment,
  required final Set<String> ticked,
  required final ValueChanged<String> onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.visitWorkDone,
          style: context.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final item in equipment)
              FilterChip(
                label: Text(item.workLabel(l10n)),
                selected: ticked.contains(item.id),
                onSelected: (_) => onToggle(item.id),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}
