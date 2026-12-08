import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The shown week's day chips between the arrows that move it.
class const BookingDayPicker({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const _PreviousWeek(),
        const Expanded(child: _DayStrip()),
        IconButton(
          tooltip: context.l10n.bookingNextWeek,
          onPressed: () => context.read<BookingCubit>().nextWeek(),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class const _PreviousWeek() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final canGoBack = context.select<BookingCubit, bool>((cubit) => cubit.state.canGoBack);
    return IconButton(
      tooltip: context.l10n.bookingPreviousWeek,
      onPressed: canGoBack ? () => context.read<BookingCubit>().previousWeek() : null,
      icon: const Icon(Icons.chevron_left),
    );
  }
}

class const _DayStrip() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = context.select<BookingCubit, int>((cubit) => cubit.state.days.length);
    return ChipStrip(
      itemCount: count,
      itemBuilder: (context, index) => _DayChip(index: index),
      prototypeLabel: const _DayLabel(date: ' ', count: ' '),
    );
  }
}

class const _DayChip({required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (day, isSelected) = context.select<BookingCubit, (BookingDayViewModel?, bool)>(
      (cubit) => (cubit.state.days.elementAtOrNull(index), index == cubit.state.selectedDay),
    );
    if (day == null) return const SizedBox.shrink();
    return ChoiceChip(
      selected: isSelected,
      onSelected: (_) => context.read<BookingCubit>().selectDay(index),
      label: _DayLabel(date: day.dateLabel(context.l10n), count: day.countLabel(context.l10n)),
    );
  }
}

/// Also the strip's prototype, with blank texts, so both are as tall.
class const _DayLabel({required final String date, required final String count})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(date),
        Text(count, style: context.textTheme.labelSmall),
      ],
    );
  }
}
