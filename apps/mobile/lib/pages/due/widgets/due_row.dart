import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta/pages/booking/booking_sheet.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One client of the due list: status, booking or SMS, "Dzwoń"; a tap opens the card.
class const DueRow({
  super.key,
  required final DueListItemViewModel item,
  required final ValueChanged<String> onOpen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final subtitle = item.subtitle(l10n);
    return BottomHairline(
      child: ListTile(
        title: Text(item.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (subtitle != null) Text(subtitle),
            const SizedBox(height: AppSpacing.xs),
            // A Wrap, so the button drops to its own line at large font sizes.
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DueStatusTag(status: item.status),
                if (item.bookingAt case final startsAt?)
                  BookingTag(startsAt: startsAt)
                else if (item.smsStatus case final status?)
                  SmsStatusTag(status: status),
                TextButton(
                  onPressed: () => BookingSheet.show(context, clientId: item.id),
                  child: Text(item.bookingAt == null ? l10n.bookingOpen : l10n.bookingChange),
                ),
              ],
            ),
          ],
        ),
        trailing: item.phone == null
            ? null
            : OutlinedButton(
                // The theme stretches buttons to full width; a trailing one cannot.
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => launchExternal(context, Uri(scheme: 'tel', path: item.phone)),
                child: Text(l10n.dueCall),
              ),
        onTap: () => onOpen(item.id),
      ),
    );
  }
}
