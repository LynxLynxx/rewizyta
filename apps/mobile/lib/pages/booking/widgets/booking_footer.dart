import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The fixed-time switch, then book and, for an existing booking, cancel.
class const BookingFooter({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FixedTimeSwitch(),
        SizedBox(height: AppSpacing.sm),
        _Buttons(),
      ],
    );
  }
}

class const _FixedTimeSwitch() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isTimeFixed = context.select<BookingCubit, bool>((cubit) => cubit.state.isTimeFixed);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(context.l10n.bookingFixedTime),
      value: isTimeFixed,
      onChanged: (value) => context.read<BookingCubit>().setTimeFixed(value: value),
    );
  }
}

class const _Buttons() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (canBook, slot, hasBooking, isSaving) = context
        .select<BookingCubit, (bool, DateTime?, bool, bool)>(
          (cubit) => (
            cubit.state.canBook,
            cubit.state.selectedSlot,
            cubit.state.hasBooking,
            cubit.state.isSaving,
          ),
        );
    final title = hasBooking ? l10n.bookingChange : l10n.bookingOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          onPressed: canBook ? () => context.read<BookingCubit>().book() : null,
          child: Text(slot == null ? title : l10n.bookingConfirm(formatBooking(l10n, slot))),
        ),
        if (hasBooking) ...[
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.colorScheme.error),
            onPressed: isSaving ? null : () => context.read<BookingCubit>().cancel(),
            child: Text(l10n.bookingCancel),
          ),
        ],
      ],
    );
  }
}
