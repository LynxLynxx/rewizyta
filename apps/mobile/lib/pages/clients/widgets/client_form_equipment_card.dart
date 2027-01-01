import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_next_due_box.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One equipment row. Keyed by the row, so removing one keeps the others' text.
class const ClientFormEquipmentCard({super.key, required final ClientFormEquipmentRow row})
    extends StatelessWidget {
  void _remove(BuildContext context) {
    final cubit = context.read<ClientFormCubit>();
    final l10n = context.l10n;
    final index = cubit.state.equipment.indexOf(row);
    cubit.removeEquipment(row.rowKey);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(l10n.equipmentRemoved),
          action: SnackBarAction(
            label: l10n.undo,
            onPressed: () => cubit.restoreEquipment(row, index),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final serviceTypes = context.select<ClientFormCubit, List<ServiceTypeViewModel>>(
      (cubit) => cubit.state.serviceTypes,
    );
    ClientFormCubit cubit() => context.read<ClientFormCubit>();
    return _Card(
      row: row,
      serviceTypes: serviceTypes,
      onServiceType: (id) => cubit().updateEquipment(row.rowKey, serviceTypeId: id),
      onLabel: (value) => cubit().updateEquipment(row.rowKey, label: value),
      onLastVisit: (value) => cubit().updateEquipment(row.rowKey, lastVisit: value),
      onRemove: () => _remove(context),
    );
  }
}

/// Service chips, an optional label and the last visit with what it makes the
/// next due date.
class const _Card({
  required final ClientFormEquipmentRow row,
  required final List<ServiceTypeViewModel> serviceTypes,
  required final ValueChanged<String> onServiceType,
  required final ValueChanged<String> onLabel,
  required final ValueChanged<String> onLastVisit,
  required final VoidCallback onRemove,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chips = ClientFormState.offeredServiceTypes(serviceTypes, row);
    return Card(
      // Off, or the row's texts merge into one node, read apart from its chips.
      semanticContainer: false,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldLabel(label: l10n.clientFormService),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final type in chips)
                  ChoiceChip(
                    label: Text(type.localizedName(l10n)),
                    selected: type.id == row.serviceTypeId,
                    onSelected: (_) => onServiceType(type.id),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            LimitedField(
              label: l10n.clientFormEquipmentLabel,
              limit: TextLimits.name,
              initialValue: row.label,
              builder: (controller, formatters) => TextFormField(
                controller: controller,
                inputFormatters: formatters,
                onChanged: onLabel,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(hintText: l10n.clientFormEquipmentLabelHint),
              ),
            ),
            LimitedField(
              label: l10n.clientFormLastVisit,
              limit: TextLimits.shortValue,
              initialValue: row.lastVisit,
              builder: (controller, formatters) => TextFormField(
                controller: controller,
                inputFormatters: formatters,
                readOnly: row.isLastVisitLocked,
                onChanged: onLastVisit,
                keyboardType: TextInputType.datetime,
                textInputAction: TextInputAction.next,
                style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
                decoration: InputDecoration(hintText: l10n.clientFormLastVisitHint),
              ),
            ),
            ClientFormNextDueBox(row: row),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: context.colorScheme.error),
                onPressed: onRemove,
                child: Text(l10n.clientFormRemoveEquipment),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
