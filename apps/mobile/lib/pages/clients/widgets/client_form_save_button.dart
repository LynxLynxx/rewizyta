import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

class const ClientFormSaveButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final canSave = context.select<ClientFormCubit, bool>((cubit) => cubit.state.canSave);
    return FilledButton(
      onPressed: canSave ? () => context.read<ClientFormCubit>().save() : null,
      child: Text(context.l10n.clientFormSave),
    );
  }
}
