import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/write_confirmation.dart';
import 'package:rewizyta/pages/booking/widgets/booking_form.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Umów termin": a bottom sheet, not a route (`docs/APP_FLOW.md`,
/// "Navigation"). Picks a day of the coming week and a free hour; a client
/// with a booking moves it here or cancels it.
class const BookingSheet({super.key, required final String clientId}) extends StatelessWidget {
  static Future<void> show(BuildContext context, {required String clientId}) {
    return showAppSheet<void>(context, builder: (context) => BookingSheet(clientId: clientId));
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<BookingCubit>()..init(clientId),
      child: const BookingSheetView(),
    );
  }
}

@visibleForTesting
class const BookingSheetView({super.key}) extends StatefulWidget {
  @override
  State<BookingSheetView> createState() => _BookingSheetViewState();
}

class _BookingSheetViewState()
    extends State<BookingSheetView>
    with
        ErrorHandlerStateMixin<BookingCubit, BookingSheetView>,
        SignalHandlerStateMixin<BookingCubit, BookingSignal, BookingSheetView> {
  @override
  void handleSignal(BookingSignal signal) {
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showWriteConfirmation(switch (signal) {
      BookingSignal.booked => l10n.bookingBooked,
      BookingSignal.cancelled => l10n.bookingCancelled,
    });
    // A sheet already closing must not pop the page under it.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return BlocSelector<BookingCubit, BookingState, bool>(
      selector: (state) => state.isLoading,
      builder: (context, isLoading) => isLoading
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : const BookingForm(),
    );
  }
}
