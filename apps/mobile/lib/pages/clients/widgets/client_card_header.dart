import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta/pages/booking/booking_sheet.dart';
import 'package:rewizyta/pages/directions/directions_sheet.dart';
import 'package:rewizyta/pages/sms/sms_sheet.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The top of the client card, as a sliver: who and where, the actions and
/// the status tags. A list, so each line stays its own semantics node.
class const SliverClientCardHeader({super.key, required final ClientDetailViewModel client})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final address = client.addressLabel;
    // Side by side, large text breaks the labels inside the words.
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final call = OutlinedButton.icon(
      onPressed: () => launchExternal(context, Uri(scheme: 'tel', path: client.phone)),
      icon: const Icon(Icons.call_outlined),
      label: Text(context.l10n.clientCall),
    );
    final sms = OutlinedButton.icon(
      onPressed: () => SmsSheet.show(
        context,
        phone: client.phone!,
        text: client.sms?.text(context.l10n) ?? '',
      ),
      icon: const Icon(Icons.sms_outlined),
      label: Text(context.l10n.clientSms),
    );
    return SliverList.list(
      children: [
        Text(client.name, style: textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          client.addressLabel ?? context.l10n.clientNoAddress,
          style: textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
        ),
        if (client.phoneLabel != null)
          Text(
            client.phoneLabel!,
            style: textTheme.bodyMedium?.copyWith(
              fontFamily: AppFonts.mono,
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
        if (!client.remindersEnabled)
          Text(
            context.l10n.clientRemindersOff,
            style: textTheme.bodyMedium?.copyWith(color: context.appColors.text2),
          ),
        if (client.phone != null) ...[
          const SizedBox(height: AppSpacing.md),
          if (stacked)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.sm,
              children: [call, sms],
            )
          else
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: call),
                Expanded(child: sms),
              ],
            ),
        ],
        // Its own row: a third button beside Zadzwoń and SMS wraps their
        // labels on a phone.
        if (address != null) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => DirectionsSheet.show(context, address: address),
            icon: const Icon(Icons.directions_outlined),
            label: Text(context.l10n.directions),
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: () => BookingSheet.show(context, clientId: client.id),
          icon: const Icon(Icons.event_outlined),
          label: Text(
            client.bookingAt == null ? context.l10n.bookingOpen : context.l10n.bookingChange,
          ),
        ),
        if (client.status != null || client.bookingAt != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              if (client.status != null) DueStatusTag(status: client.status!),
              if (client.bookingAt != null) BookingTag(startsAt: client.bookingAt!),
            ],
          ),
        ],
      ],
    );
  }
}
