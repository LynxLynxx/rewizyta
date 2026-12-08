import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/src/tags/status_tag.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';

/// A status by colour and word, never colour alone (`docs/DESIGN_BRIEF.md`,
/// "Status").
class const DueStatusTag({super.key, required final DueStatusViewModel status})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final (background, foreground) = switch (status.kind) {
      DueStatusKind.overdue => (colors.overdueBackground, colors.overdueForeground),
      DueStatusKind.today || DueStatusKind.soon => (colors.soonBackground, colors.soonForeground),
      DueStatusKind.later || DueStatusKind.none => (colors.laterBackground, colors.laterForeground),
    };
    return StatusTag(
      label: status.localizedLabel(context.l10n),
      background: background,
      foreground: foreground,
    );
  }
}
