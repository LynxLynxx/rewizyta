import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// A chip per free hour of the chosen day.
class const BookingSlots({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<BookingCubit, int>((cubit) => cubit.state.slots.length);
    if (count == 0) {
      return Text(
        context.l10n.bookingNoSlots,
        style: context.textTheme.bodyMedium?.copyWith(
          color: context.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [for (var index = 0; index < count; index++) _SlotChip(index: index)],
    );
  }
}

class const _SlotChip({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (hour, isSelected) = context.select<BookingCubit, (DateTime?, bool)>((cubit) {
      final hour = cubit.state.slots.elementAtOrNull(index);
      return (hour, hour == cubit.state.selectedSlot);
    });
    if (hour == null) return const SizedBox.shrink();
    return ChoiceChip(
      label: Text(formatTime(hour)),
      selected: isSelected,
      onSelected: (_) => context.read<BookingCubit>().selectSlot(hour),
    );
  }
}
