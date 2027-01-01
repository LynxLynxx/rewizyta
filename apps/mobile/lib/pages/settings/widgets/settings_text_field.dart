import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One text field of the settings form. It reads its value once, as a
/// `TextFormField` does (`SettingsBody`'s version key resets it), and selects
/// only whether the service's verdict is [error].
class const SettingsTextField({
  super.key,
  required final String label,
  required final int limit,
  required final String Function(SettingsState state) valueOf,
  required final void Function(SettingsCubit cubit, String value) onChanged,
  final ProfileValidationError? error,
  final String? hint,
  final TextInputType? keyboardType,
  final TextCapitalization textCapitalization = TextCapitalization.none,
  final bool isMono = false,
  final int maxLines = 1,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasError = context.select<SettingsCubit, bool>(
      (cubit) => error != null && cubit.state.error == error,
    );
    return LimitedField(
      label: label,
      limit: limit,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: valueOf(context.read<SettingsCubit>().state),
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => onChanged(context.read<SettingsCubit>(), value),
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
        maxLines: maxLines,
        style: isMono ? context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono) : null,
        decoration: InputDecoration(
          hintText: hint,
          errorText: hasError ? error!.localizedMessage(context) : null,
        ),
      ),
    );
  }
}
