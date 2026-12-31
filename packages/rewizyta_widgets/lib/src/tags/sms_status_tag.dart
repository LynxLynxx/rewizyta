import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/src/tags/status_tag.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// Whether the client has been reminded by SMS (`docs/DESIGN_BRIEF.md`,
/// "Status").
class const SmsStatusTag({super.key, required final SmsStatus status}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (background, foreground) = switch (status) {
      SmsStatus.sent || SmsStatus.delivered => (colors.doneBackground, colors.doneForeground),
      SmsStatus.waiting => (colors.laterBackground, colors.laterForeground),
      SmsStatus.failed => (colors.overdueBackground, colors.overdueForeground),
    };
    return StatusTag(
      label: status.localizedLabel(context.l10n),
      background: background,
      foreground: foreground,
    );
  }
}
