import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta/common/pop_if_current.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// "Save your data first", with the way out to do it.
class const DeleteAccountExportHint({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isEditing = context.select<DeleteAccountCubit, bool>((cubit) => cubit.state.isEditing);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.accountDeleteExportHint),
        NeedsInternet(
          onPressed: isEditing ? () => context.popIfCurrent(true) : null,
          builder: (onPressed) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: onPressed, child: Text(l10n.accountExport)),
          ),
        ),
      ],
    );
  }
}
