import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A label on the left and a value, in the mono font, on the right.
class const LabelValueRow({
  super.key,
  required final String label,
  required final String value,
  final TextStyle? style,
  final FontWeight? valueWeight,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(
          value,
          style: (style ?? const TextStyle()).copyWith(
            fontFamily: AppFonts.mono,
            fontWeight: valueWeight,
          ),
        ),
      ],
    );
  }
}
