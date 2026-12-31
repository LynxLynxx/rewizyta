import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Runs an account sheet's [submit] and tells the outcome. The sheet may be gone
/// when it arrives, so what tells it is taken before the call (see
/// `showWriteConfirmation`). A failure is a toast only when the sheet is no
/// longer fully open, otherwise the sheet shows it itself. It pops nothing:
/// that is [onDone]'s.
Future<void> submitFromSheet(
  BuildContext context, {
  required Future<({bool isDone, LocalizedException? error})> Function() submit,
  required String Function(BuildContext) successText,
  required String Function(BuildContext, LocalizedException) failureText,
  VoidCallback? onDone,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  // Not `mounted`: a swiped sheet stays mounted while it slides out.
  final route = ModalRoute.of(context);
  // An earlier attempt's failure is stale from here on.
  messenger
    ..clearSnackBars()
    ..removeCurrentSnackBar();
  final (:isDone, :error) = await submit();
  if (!messenger.mounted) return;
  final toast = messenger.context;
  if (isDone) {
    onDone?.call();
    // One toast, also when a reopened sheet's call ends right after.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(successText(toast))));
  } else if (error != null &&
      // A sheet being dragged down is still current, but its animation is not completed.
      !((route?.isCurrent ?? false) && (route?.animation?.isCompleted ?? false))) {
    final text = failureText(toast, error);
    // shortcut: missed by someone who stays in a reopened sheet over 25 s, show it on close then.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 25), showCloseIcon: true),
      );
  }
}
