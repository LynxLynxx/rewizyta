import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/month/widgets/month_services_card.dart';
import 'package:rewizyta/pages/month/widgets/month_stats.dart';
import 'package:rewizyta/pages/month/widgets/month_switcher.dart';
import 'package:rewizyta/pages/month/widgets/month_weeks_card.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Below the app bar: the spinner, the failed read, or the switcher over the month's numbers.
class const MonthBody({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (status, summary) = context
        .select<MonthSummaryCubit, (ListStatus, MonthSummaryViewModel?)>(
          (cubit) => (cubit.state.status, cubit.state.summary),
        );
    if (status == ListStatus.failed) return EmptyMessage(text: context.l10n.listLoadFailed);
    if (summary == null) return const Center(child: CircularProgressIndicator());
    return _MonthBody(summary: summary);
  }
}

class const _MonthBody({required final MonthSummaryViewModel summary}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const sidePadding = EdgeInsets.symmetric(horizontal: AppSpacing.md);
    // A fixed handful of cards, so a plain list is fine.
    return ListView(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.lg),
      children: [
        Padding(
          padding: sidePadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.md,
            children: [
              const MonthSwitcher(),
              MonthStats(summary: summary),
            ],
          ),
        ),
        if (summary.isEmpty)
          EmptyMessage(title: l10n.monthEmpty, text: l10n.monthEmptyHint)
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [
                MonthWeeksCard(weeks: summary.weeks),
                MonthServicesCard(services: summary.services),
              ],
            ),
          ),
      ],
    );
  }
}
