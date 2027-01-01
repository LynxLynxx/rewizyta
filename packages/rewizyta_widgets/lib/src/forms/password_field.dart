import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/src/forms/limited_field.dart';

/// A labelled, hidden password input. [initialValue] is read once, as a
/// TextFormField does. [isNewPassword] tells a password manager to offer one
/// to save rather than fill the kept one.
class const PasswordField({
  super.key,
  required final String label,
  required final ValueChanged<String> onChanged,
  final String initialValue = '',
  final ValueChanged<String>? onSubmitted,
  final String? errorText,
  final String? helperText,
  final bool enabled = true,
  final TextInputAction textInputAction = TextInputAction.done,
  final bool isNewPassword = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: label,
      limit: TextLimits.password,
      initialValue: initialValue,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        enabled: enabled,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: textInputAction,
        autofillHints: [
          if (isNewPassword) AutofillHints.newPassword else AutofillHints.password,
        ],
        decoration: InputDecoration(errorText: errorText, helperText: helperText),
      ),
    );
  }
}
