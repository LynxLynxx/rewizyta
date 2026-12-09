import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/router/routes/routing/due_route.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Wolne." (or why the day is missing) and the way to Terminy.
class const TodayEmpty({super.key, final String? title, required final String text})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return EmptyMessage(
      title: title,
      text: text,
      action: OutlinedButton(
        onPressed: () => const DueRoute().go(context),
        child: Text(context.l10n.todayOpenDue),
      ),
    );
  }
}
