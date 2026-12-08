import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

enum _Action() {
  wait,
  retry,
  wipe,
}

/// The progress, the retry or the wipe. Selects only which of the three, so a
/// second failure with another reason leaves the button alone.
class const RestoreAction({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocSelector<RestoreCubit, RestoreState, _Action>(
      selector: (state) => switch (state) {
        RestoreRunning() => _Action.wait,
        RestoreFailed() => _Action.retry,
        RestoreOtherAccount() => _Action.wipe,
      },
      builder: (context, action) => _RestoreAction(
        action: action,
        onRetry: () => unawaited(context.read<RestoreCubit>().retry()),
        onWipe: () => unawaited(context.read<RestoreCubit>().wipeOtherAccount()),
      ),
    );
  }
}

class const _RestoreAction({
  required final _Action action,
  required final VoidCallback onRetry,
  required final VoidCallback onWipe,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (action) {
      // The heading above already says what runs.
      _Action.wait => const Center(child: CircularProgressIndicator()),
      _Action.retry => FilledButton(onPressed: onRetry, child: Text(l10n.restoreRetry)),
      _Action.wipe => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: context.colorScheme.error,
          foregroundColor: context.colorScheme.onError,
        ),
        onPressed: onWipe,
        child: Text(l10n.restoreWipe),
      ),
    };
  }
}
