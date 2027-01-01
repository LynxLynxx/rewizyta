import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// The app's dialog: a title, a text, the main [action] and, where there is a
/// choice, [cancel] under it. The action pops `true`, cancel pops `false`.
/// The look is `ThemeData.dialogTheme`.
class const AppDialog({
  required final String title,
  required final String message,
  required final String action,
  final String? cancel,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(_padding, _padding, _padding, 0),
      contentPadding: const EdgeInsets.fromLTRB(_padding, 12, _padding, _padding),
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Padding(
            // 20 with the column's spacing.
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(message),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action, textAlign: TextAlign.center),
          ),
          if (cancel case final cancel?)
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(cancel, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }

  static const _padding = 20.0;
}
