import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/catalog/service_type_sheet.dart';
import 'package:rewizyta/pages/catalog/widgets/service_type_row.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The spinner or the catalogue. It renders the whole state, and
/// `CatalogCubit` builds `trades` fresh per emit, so there is nothing narrower
/// to select.
class const CatalogBody({super.key, required final VoidCallback onAddTrade})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CatalogCubit, CatalogState>(
      builder: (context, state) {
        if (state.status == ListStatus.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        return _CatalogList(
          isFailed: state.status == ListStatus.failed,
          trades: state.trades,
          onAddTrade: onAddTrade,
          onRestoreDefaults: () => context.read<CatalogCubit>().restoreDefaults(),
        );
      },
    );
  }
}

/// A fixed handful of rows, so not a lazy builder.
class const _CatalogList({
  required final bool isFailed,
  required final List<CatalogTradeViewModel> trades,
  required final VoidCallback onAddTrade,
  required final VoidCallback onRestoreDefaults,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(l10n.catalogTitle, style: context.textTheme.headlineMedium),
        ),
        if (isFailed)
          EmptyMessage(text: l10n.listLoadFailed)
        else if (trades.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(l10n.catalogEmpty, style: context.textTheme.bodyLarge),
          ),
        // Flat, so each label, row and button is its own node for screen
        // readers (and Maestro), as on the due list.
        for (final trade in trades) ...[
          SectionLabel(
            text: trade.localizedName(l10n),
            color: context.appColors.accentText,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
            ),
          ),
          for (final type in trade.serviceTypes)
            ServiceTypeRow(key: ValueKey(type.id), tradeId: trade.id, type: type),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
            child: OutlinedButton(
              onPressed: () => ServiceTypeSheet.show(context, tradeId: trade.id),
              child: Text(l10n.catalogAddServiceType),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.lg, AppSpacing.md, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton(onPressed: onAddTrade, child: Text(l10n.catalogAddTrade)),
              const SizedBox(height: AppSpacing.sm),
              TextButton(onPressed: onRestoreDefaults, child: Text(l10n.catalogRestoreDefaults)),
            ],
          ),
        ),
      ],
    );
  }
}
