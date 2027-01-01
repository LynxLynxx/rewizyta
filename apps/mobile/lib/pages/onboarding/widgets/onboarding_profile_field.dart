import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// One labelled field of the first-run screen, writing into [OnboardingCubit].
class const OnboardingProfileField({
  required final String label,
  required final int limit,
  required final String Function(OnboardingState state) valueOf,
  required final void Function(OnboardingCubit cubit, String value) onChanged,
  final String? hint,
  final String? errorText,
  final TextInputType? keyboardType,
  final TextCapitalization textCapitalization = TextCapitalization.none,
  final bool isMono = false,
  final bool readOnly = false,

  /// Typed as is: the keyboard neither corrects, suggests nor learns it.
  final bool isVerbatim = false,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LimitedField(
      label: label,
      limit: limit,
      // Read once: selecting it would rebuild per keystroke.
      // ignore: leancode_lint/avoid_context_read_in_build
      initialValue: valueOf(context.read<OnboardingCubit>().state),
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: (value) => onChanged(context.read<OnboardingCubit>(), value),
        readOnly: readOnly,
        autocorrect: !isVerbatim,
        enableSuggestions: !isVerbatim,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        textInputAction: TextInputAction.next,
        style: isMono ? context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono) : null,
        // A server's refusal is a sentence or two: never cut off.
        decoration: InputDecoration(hintText: hint, errorText: errorText, errorMaxLines: 5),
      ),
    );
  }
}
