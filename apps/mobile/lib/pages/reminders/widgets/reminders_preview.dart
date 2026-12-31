import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The reminder as a client reads it, filled with the profile's details.
class const RemindersPreview({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (template, business, phone) = context.select<RemindersCubit, (String, String, String)>(
      (cubit) => (
        cubit.state.settings?.template ?? '',
        cubit.state.settings?.businessName ?? '',
        cubit.state.settings?.phone ?? '',
      ),
    );
    final text = smsPreview(context.l10n, template, business: business, phone: phone);
    return SmsPreviewCard(preview: SmsPreviewViewModel.of(text));
  }
}
