import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

extension WriteConfirmation on ScaffoldMessengerState {
  /// Confirms a local write with [text] and, with [onUndo], a "Cofnij".
  /// Offline the toast adds that the change goes out once the connection is
  /// back (`docs/APP_FLOW.md`, "Cross-cutting behaviour").
  ///
  /// Reads the connection when called (a queued toast keeps that wording), from the messenger's own context:
  /// that one is still there after the page or the sheet has closed.
  void showWriteConfirmation(String text, {VoidCallback? onUndo}) {
    final l10n = context.l10n;
    final isOffline = context.read<ConnectionCubit>().state.isOffline;
    // The message brings the full stop; most texts already end with one.
    final sentence = text.endsWith('.') ? text.substring(0, text.length - 1) : text;
    showSnackBar(
      SnackBar(
        content: Text(isOffline ? l10n.offlineConfirmation(sentence) : text),
        action: onUndo == null ? null : SnackBarAction(label: l10n.undo, onPressed: onUndo),
        // A toast with an action would otherwise stay and hold back the next one.
        persist: false,
      ),
    );
  }
}
