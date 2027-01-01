import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// The app's dialog: a title, a text, the main [action] and, where there is a
/// choice, [cancel] under it. The action pops `true`, cancel pops `false`.
/// The look is `ThemeData.dialogTheme`.
///
/// Not an `AlertDialog`: that one shrinks its padding as the text grows.
class const AppDialog({
  required final String title,
  required final String message,
  required final String action,
  final String? cancel,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).dialogTheme;
    return Dialog(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                namesRoute: true,
                container: true,
                child: Text(title, style: theme.titleTextStyle),
              ),
              const SizedBox(height: 12),
              Text(message, style: theme.contentTextStyle),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(action, textAlign: TextAlign.center),
              ),
              if (cancel case final cancel?) ...[
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(cancel, textAlign: TextAlign.center),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
