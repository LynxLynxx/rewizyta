import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/booking/widgets/booking_day_picker.dart';
import 'package:rewizyta/pages/booking/widgets/booking_footer.dart';
import 'package:rewizyta/pages/booking/widgets/booking_proposals.dart';
import 'package:rewizyta/pages/booking/widgets/booking_slots.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The loaded booking sheet.
class const BookingForm({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.lg, AppSpacing.md, AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(),
          SizedBox(height: AppSpacing.md),
          BookingProposals(),
          BookingDayPicker(),
          SizedBox(height: AppSpacing.md),
          BookingSlots(),
          SizedBox(height: AppSpacing.sm),
          BookingFooter(),
        ],
      ),
    );
  }
}

class const _Title() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasBooking = context.select<BookingCubit, bool>((cubit) => cubit.state.hasBooking);
    return Text(
      hasBooking ? context.l10n.bookingChange : context.l10n.bookingOpen,
      style: context.textTheme.headlineSmall,
    );
  }
}
