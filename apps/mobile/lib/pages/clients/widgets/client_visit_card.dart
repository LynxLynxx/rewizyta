import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One visit in the history; a tap opens it on the visit sheet to correct or
/// delete it.
class const ClientVisitCard({
  super.key,
  required final String clientId,
  required final ClientVisitViewModel visit,
}) extends StatelessWidget {
  Future<void> _open(BuildContext context) async {
    final cubit = context.read<ClientDetailCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final deleted = await VisitSheet.show(context, clientId: clientId, visitId: visit.id);
    if (deleted != true) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.visitDeleted),
        action: SnackBarAction(label: l10n.undo, onPressed: () => cubit.restoreVisit(visit.id)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final text2 = context.appColors.text2;
    return MergeSemantics(
      child: Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      visit.dateLabel,
                      style: textTheme.bodyLarge?.copyWith(
                        fontFamily: AppFonts.mono,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (visit.priceLabel != null)
                      Text(
                        l10n.visitPriceAmount(visit.priceLabel!),
                        style: textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                      ),
                  ],
                ),
                for (final item in visit.work)
                  Text(item.workLabel(l10n), style: textTheme.bodyMedium?.copyWith(color: text2)),
                if (visit.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(visit.note!, style: textTheme.bodyMedium),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
