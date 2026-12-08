import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/src/tags/status_tag.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// "umówiony pn 29.09, 09:30", in the same shape as the due status tag. On the
/// client card and the due list row.
class const BookingTag({super.key, required final DateTime startsAt}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return StatusTag(
      label: context.l10n.bookingTag(formatBooking(context.l10n, startsAt)),
      background: colors.doneBackground,
      foreground: colors.doneForeground,
    );
  }
}
