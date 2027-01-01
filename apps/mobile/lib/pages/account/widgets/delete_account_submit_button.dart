import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/needs_internet.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const DeleteAccountSubmitButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (canSubmit, isBusy) = context.select<DeleteAccountCubit, (bool, bool)>(
      (cubit) => (cubit.state.canSubmit, cubit.state.status == DeleteAccountStatus.deleting),
    );
    return NeedsInternet(
      onPressed: canSubmit ? () => unawaited(_submit(context)) : null,
      builder: (onPressed) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: context.colorScheme.error,
          foregroundColor: context.colorScheme.onError,
        ),
        onPressed: onPressed,
        child: isBusy
            ? Semantics(
                liveRegion: true,
                label: context.l10n.signInBusy,
                child: const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : Text(context.l10n.accountDeleteSubmit),
      ),
    );
  }

  /// The sheet may be gone when the outcome arrives, so what tells it is taken
  /// before the call (see `showWriteConfirmation`). It never pops the sheet.
  static Future<void> _submit(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    // Not `mounted`: a swiped sheet stays mounted while it slides out.
    final route = ModalRoute.of(context);
    final cubit = context.read<DeleteAccountCubit>();
    // A second tap before the rebuild: it runs nothing, so it clears nothing.
    if (!cubit.state.canSubmit) return;
    // An earlier attempt's failure is stale from here on.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    final (:isDeleted, :error) = await cubit.submit();
    if (!messenger.mounted) return;
    final toast = messenger.context;
    if (isDeleted) {
      // One toast, also when a reopened sheet's deletion ends right after.
      messenger
        ..clearSnackBars()
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(toast.l10n.accountDeleted)));
    } else if (error != null &&
        // A sheet being dragged down is still current, but its animation is not completed.
        !((route?.isCurrent ?? false) && (route?.animation?.isCompleted ?? false))) {
      final text = DeleteAccountState.isRefusedPassword(error)
          ? toast.l10n.accountPasswordWrong
          : error.message(toast);
      // shortcut: missed by someone who stays in a reopened sheet over 25 s, show it on close then.
      messenger
        ..clearSnackBars()
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: const Duration(seconds: 25),
            showCloseIcon: true,
          ),
        );
    }
  }
}
