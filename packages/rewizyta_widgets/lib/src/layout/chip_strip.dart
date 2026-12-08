import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/src/theme/app_theme.dart';

/// A sideways strip of chips that builds only the chips near the viewport.
///
/// A horizontal list has no height of its own, so the strip takes it from an
/// invisible chip around [prototypeLabel]: the same widgets as a real label,
/// with blank texts (`' '`), so it grows with the user's text size exactly as
/// the real chips do. A `Chip`, so finders for the real chips never see it.
class const ChipStrip({
  super.key,
  required final int itemCount,
  required final IndexedWidgetBuilder itemBuilder,
  required final Widget prototypeLabel,
  final EdgeInsets padding = EdgeInsets.zero,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Visibility(
          visible: false,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Padding(
            padding: EdgeInsets.only(top: padding.top, bottom: padding.bottom),
            child: SizedBox(
              width: double.infinity,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Chip(label: prototypeLabel),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: padding,
            itemCount: itemCount,
            separatorBuilder: (context, index) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: itemBuilder,
          ),
        ),
      ],
    );
  }
}
