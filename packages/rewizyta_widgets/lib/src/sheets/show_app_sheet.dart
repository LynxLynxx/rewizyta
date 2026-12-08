import 'package:material_ui/material_ui.dart';

/// The app's bottom sheet: as tall as its content needs, inside the safe area,
/// and on the root navigator, so it covers the tab bar when a screen inside a
/// tab opens it.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: builder,
  );
}
