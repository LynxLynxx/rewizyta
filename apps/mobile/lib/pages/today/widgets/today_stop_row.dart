import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/today/widgets/today_drag_handle.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A stop that is not the card: time, name, "town · service", then a status
/// tag, or on a planned stop the km from the one before.
class const TodayStopRow({
  super.key,
  required final int index,
  required final TodayStopViewModel stop,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final subtitle = stop.subtitle(l10n);
    final tag = switch (stop.status) {
      TodayStopStatus.done => (l10n.todayDoneTag, colors.doneBackground, colors.doneForeground),
      TodayStopStatus.noShow => (
        l10n.todayNoShowTag,
        colors.laterBackground,
        colors.laterForeground,
      ),
      TodayStopStatus.planned => null,
    };
    final legLabel = stop.legLabel(l10n);
    final trailing = switch (tag) {
      (final text, final background, final foreground) => StatusTag(
        label: text,
        background: background,
        foreground: foreground,
      ),
      null when legLabel != null => Text(
        legLabel,
        // Words, not the tildes.
        semanticsLabel: stop.legSpokenLabel(l10n),
        style: context.textTheme.labelMedium?.copyWith(
          color: context.colorScheme.onSurfaceVariant,
        ),
      ),
      null => null,
    };
    // At large text the time and a trailing tag or km leave the name no room,
    // so they move under the text lines.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colorScheme.outlineVariant)),
      ),
      // The handle sits outside the tap target, so touching it never opens Klient.
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () {
                final cubit = context.read<TodayCubit>();
                openClientCard(
                  context,
                  stop.clientId,
                  onUndo: () => cubit.restoreClient(stop.clientId),
                );
              },
              child: ConstrainedBox(
                // A minimum, so the row grows with large text.
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 50),
                        child: Text(
                          formatTime(stop.startsAt),
                          style: context.textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stop.name,
                              style: context.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (subtitle != null)
                              Text(
                                subtitle,
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            if (trailing != null && stacked) ...[
                              const SizedBox(height: AppSpacing.xs),
                              trailing,
                            ],
                          ],
                        ),
                      ),
                      if (trailing != null && !stacked) ...[
                        const SizedBox(width: AppSpacing.sm),
                        trailing,
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          TodayDragHandle(index: index),
        ],
      ),
    );
  }
}
