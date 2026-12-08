import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_equipment_card.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The equipment rows and "Dodaj urządzenie". A client has a handful, so they
/// are a column and not a lazy list.
class const ClientFormEquipmentList({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (equipment, canAddEquipment) = context
        .select<ClientFormCubit, (List<ClientFormEquipmentRow>, bool)>(
          (cubit) => (cubit.state.equipment, cubit.state.canAddEquipment),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in equipment) ClientFormEquipmentCard(key: ValueKey(row.rowKey), row: row),
        if (canAddEquipment)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: OutlinedButton(
              onPressed: () => context.read<ClientFormCubit>().addEquipment(),
              child: Text(context.l10n.clientFormAddEquipment),
            ),
          ),
      ],
    );
  }
}
