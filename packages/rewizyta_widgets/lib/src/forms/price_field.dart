import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/src/forms/limited_field.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A price in złoty, in the mono font. [initialValue] is taken once.
class const PriceField({
  super.key,
  required final String label,
  required final String initialValue,
  required final bool isInvalid,
  required final ValueChanged<String> onChanged,
  final TextInputAction? textInputAction,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LimitedField(
      label: label,
      limit: TextLimits.shortValue,
      initialValue: initialValue,
      builder: (controller, formatters) => TextFormField(
        controller: controller,
        inputFormatters: formatters,
        onChanged: onChanged,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: textInputAction,
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(
          hintText: l10n.visitPriceHint,
          errorText: isInvalid ? l10n.visitPriceInvalid : null,
        ),
      ),
    );
  }
}
