import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The heading and the reason (or the count) of the current restore state.
class const RestoreMessage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocSelector<RestoreCubit, RestoreState, (String, String)>(
      selector: (state) => switch (state) {
        RestoreRunning() => (l10n.restoreTitle, l10n.restoreLead),
        RestoreFailed(:final failure) => (
          l10n.restoreFailedTitle,
          failure.localizedMessage(l10n),
        ),
        RestoreOtherAccount(:final unsentCount) => (
          l10n.restoreOtherAccountTitle,
          l10n.restoreOtherAccountLead(unsentCount),
        ),
      },
      builder: (context, message) => _RestoreMessage(title: message.$1, lead: message.$2),
    );
  }
}

class const _RestoreMessage({required final String title, required final String lead})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // Announced when the state changes, the reason and the count with it: a
    // failure, another failure, the question. The heading stays its own node.
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            header: true,
            // Android marks a heading by its level alone.
            headingLevel: 1,
            child: Text(title, style: context.textTheme.headlineSmall),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(lead),
        ],
      ),
    );
  }
}
