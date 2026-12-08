import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "N klientów po terminie bez umówionej wizyty ›" → Terminy, as of today.
class const TodayOverdueBanner({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<TodayCubit, int>((cubit) => cubit.state.overdueUnbooked);
    return count > 0 ? _Banner(count: count) : const SizedBox.shrink();
  }
}

class const _Banner({required final int count}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.l10n.todayOverdueBanner(count);
    final radius = BorderRadius.circular(AppRadius.control);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
      child: Semantics(
        button: true,
        child: Material(
          color: colors.overdueBackground,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () => const DueRoute().go(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + AppSpacing.xs,
                ),
                // Screen readers hear the words, not the glyph.
                child: Text(
                  '$text ›',
                  semanticsLabel: text,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.overdueForeground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
