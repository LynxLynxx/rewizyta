import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_equipment.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_fields.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_reminders_switch.dart';
import 'package:rewizyta/pages/clients/widgets/client_form_save_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The form, or a spinner while an edit loads.
class const ClientFormBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (isLoading, fieldsVersion, isEditing) = context
        .select<ClientFormCubit, (bool, int, bool)>(
          (cubit) => (cubit.state.isLoading, cubit.state.fieldsVersion, cubit.state.isEditing),
        );
    return isLoading
        ? const Center(child: CircularProgressIndicator())
        : _Form(
            // A new version rebuilds the text fields, which read their value once.
            key: ValueKey(fieldsVersion),
            isEditing: isEditing,
            onPickContact: () => context.read<ClientFormCubit>().pickContact(),
          );
  }
}

class const _Form({
  super.key,
  required final bool isEditing,
  required final VoidCallback onPickContact,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      children: [
        Text(
          isEditing ? l10n.clientFormEditTitle : l10n.clientFormNewTitle,
          style: context.textTheme.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.md),
        if (!isEditing) ...[
          OutlinedButton(onPressed: onPickContact, child: Text(l10n.clientFormPickContact)),
          const SizedBox(height: AppSpacing.md),
        ],
        const ClientFormNameField(),
        const ClientFormPhoneField(),
        const ClientFormRemindersSwitch(),
        const ClientFormAddressField(),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Expanded(flex: 2, child: ClientFormPostalCodeField()),
            Expanded(flex: 3, child: ClientFormTownField()),
          ],
        ),
        Text(l10n.clientEquipment, style: context.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        const ClientFormEquipmentList(),
        const ClientFormNoteField(),
        const SizedBox(height: AppSpacing.sm),
        const ClientFormSaveButton(),
      ],
    );
  }
}
