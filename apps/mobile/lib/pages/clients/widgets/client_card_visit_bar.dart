import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Zapisz wizytę", sticky, so recording a visit is one tap wherever the card
/// is scrolled.
class const ClientCardVisitBar({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final id = context.select<ClientDetailCubit, String?>((cubit) => cubit.state.client?.id);
    if (id == null) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: FilledButton(
          onPressed: () => VisitSheet.show(context, clientId: id),
          child: Text(context.l10n.visitRecord),
        ),
      ),
    );
  }
}
