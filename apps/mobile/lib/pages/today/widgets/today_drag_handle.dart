import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Starts a drag on touch, with no long press. Screen readers reorder through
/// the list's own move actions, so the icon carries no label.
class const TodayDragHandle({super.key, required final int index}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ReorderableDragStartListener(
      index: index,
      child: SizedBox.square(
        dimension: 48,
        child: Icon(Icons.drag_handle, color: context.colorScheme.onSurfaceVariant),
      ),
    );
  }
}
