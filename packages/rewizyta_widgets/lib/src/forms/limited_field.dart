import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/src/forms/labeled_field.dart';
import 'package:rewizyta_widgets/src/theme/app_colors.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A text input of at most [limit] characters (code points, as the server
/// counts them), with a counter once fewer than a tenth is left. Every text
/// field of the app is one: [builder] makes the input and must pass it both
/// arguments.
///
/// A text that arrives longer stays whole: it can be edited and shortened, and
/// grows back at most to the length it arrived with, so undo restores it. That
/// is why the input's own `maxLength`, which cuts such a text at the first edit,
/// is not used.
class const LimitedField({
  super.key,
  required final int limit,
  required final Widget Function(
    TextEditingController controller,
    List<TextInputFormatter> formatters,
  )
  builder,
  final String? label,

  /// Taken once, for the controller the field makes when [controller] is null.
  final String initialValue = '',
  final TextEditingController? controller,
}) extends StatefulWidget {
  @override
  State<LimitedField> createState() => _LimitedFieldState();
}

class _LimitedFieldState() extends State<LimitedField> {
  late final _controller = widget.controller ?? TextEditingController(text: widget.initialValue);

  /// Fixed for the field's life. A cap that followed the current length would
  /// fall with a deletion, and undo, which runs the formatters, would be cut.
  late final int _cap;

  @override
  void initState() {
    super.initState();
    _cap = math.max(widget.limit, _controller.text.runes.length);
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.builder(_controller, [_LimitFormatter(_cap)]);
    final counter = ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, value, _) =>
          _Counter(length: value.text.runes.length, limit: widget.limit),
    );
    if (widget.label case final label?) {
      return LabeledField(label: label, footer: counter, child: field);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [field, counter],
    );
  }
}

/// Refuses what would take the text past [cap] code points. Of a paste, only the
/// part that fits comes in; the text that was there is never cut.
class const _LimitFormatter(final int cap) extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final before = oldValue.text.runes.toList();
    final after = newValue.text.runes.toList();
    if (after.length <= cap) return newValue;

    // What came in ends at the cursor. The text after it is matched first, so
    // a paste that repeats what follows does not take its place. Without a
    // cursor, the longest common ending is kept.
    final selection = newValue.selection;
    final cursor = selection.isValid ? selection.end : 0;
    final following = newValue.text.substring(cursor).runes.length;
    var end = 0;
    while (end < math.min(following, before.length) &&
        before[before.length - 1 - end] == after[after.length - 1 - end]) {
      end++;
    }
    var start = 0;
    while (start < math.min(before.length - end, after.length - end) &&
        before[start] == after[start]) {
      start++;
    }
    final head = String.fromCharCodes([
      ...after.take(start),
      ...after.sublist(start, after.length - end).take(math.max(0, cap - start - end)),
    ]);
    final text = head + String.fromCharCodes(after.skip(after.length - end));
    if (text == oldValue.text) return oldValue;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: head.length),
    );
  }
}

/// Read aloud once, when it appears: the announced sentence never changes, and
/// the count is a node of its own.
class const _Counter({required final int length, required final int limit})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if ((limit - length) * 10 >= limit) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: l10n.fieldLimitNear,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          l10n.fieldCounter(length, limit),
          semanticsLabel: l10n.fieldCounterSemantics(length, limit),
          textAlign: TextAlign.end,
          style: context.textTheme.bodySmall?.copyWith(
            fontFamily: AppFonts.mono,
            color: length > limit ? context.colorScheme.error : context.appColors.text2,
          ),
        ),
      ),
    );
  }
}
