import 'package:material_ui/material_ui.dart';

extension PopIfCurrent on BuildContext {
  /// Pops with [result], for a sheet or page that closes itself late.
  void popIfCurrent<T extends Object?>([T? result]) {
    // A route already closing must not pop the page under it.
    if (mounted && (ModalRoute.of(this)?.isCurrent ?? false)) Navigator.of(this).pop<T>(result);
  }
}
