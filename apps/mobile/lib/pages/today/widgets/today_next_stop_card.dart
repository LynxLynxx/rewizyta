import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta/pages/today/widgets/today_drag_handle.dart';
import 'package:rewizyta/pages/visits/visit_sheet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "NASTĘPNA": today's first open stop, with what the technician does next.
class const TodayNextStopCard({
  super.key,
  required final int index,
  required final TodayStopViewModel stop,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final subtitle = stop.subtitle(l10n);
    final phone = stop.phone;
    final address = stop.address;
    // The theme stretches buttons to full width; in the Wrap they sit side by
    // side and stack only at large text.
    const compact = Size(48, 48);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: context.colorScheme.primary, width: 1.5),
        borderRadius: BorderRadius.circular(AppRadius.cardLarge),
      ),
      clipBehavior: Clip.antiAlias,
      // The handle sits outside the tap target, so touching it never opens Klient.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel(text: l10n.todayNextStop, color: context.appColors.accentText),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      formatTime(stop.startsAt),
                      style: context.textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                    ),
                    Text(
                      stop.name,
                      style: context.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: context.textTheme.bodyMedium?.copyWith(
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        if (address != null)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: compact),
                            onPressed: () => DirectionsSheet.show(context, address: address),
                            child: Text(l10n.directions),
                          ),
                        if (phone != null)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: compact),
                            onPressed: () =>
                                launchExternal(context, Uri(scheme: 'tel', path: phone)),
                            child: Text(l10n.clientCall),
                          ),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: compact),
                          onPressed: () => VisitSheet.show(
                            context,
                            clientId: stop.clientId,
                            appointmentId: stop.appointmentId,
                          ),
                          child: Text(l10n.visitRecord),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: compact),
                          onPressed: () =>
                              context.read<TodayCubit>().markNoShow(stop.appointmentId),
                          child: Text(l10n.todayNoShow),
                        ),
                      ],
                    ),
                  ],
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
