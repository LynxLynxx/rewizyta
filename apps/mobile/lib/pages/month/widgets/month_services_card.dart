import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "USŁUGI": a bar per service type, longest for the one done most.
class const MonthServicesCard({super.key, required final List<MonthServiceViewModel> services})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final most = services.fold(1, (most, service) => math.max(most, service.count));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Text(
              l10n.monthServices.toUpperCase(),
              style: context.textTheme.labelMedium?.copyWith(
                color: context.colorScheme.onSurfaceVariant,
              ),
            ),
            for (final service in services)
              Column(
                key: ValueKey(service.type.id),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 5,
                children: [
                  Row(
                    spacing: AppSpacing.sm,
                    children: [
                      Expanded(
                        child: Text(
                          service.type.localizedName(l10n),
                          style: context.textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        '${service.count}',
                        style: context.textTheme.bodyMedium?.copyWith(fontFamily: AppFonts.mono),
                      ),
                    ],
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: service.count / most,
                      minHeight: 6,
                      backgroundColor: context.appColors.laterBackground,
                      color: context.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
