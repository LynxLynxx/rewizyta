import 'package:jaspr/jaspr.dart';

/// What this build knows about the launch. Tests put their own above a page; without one, the build's values count.
class Launch extends InheritedComponent {
  const Launch({
    this.isLaunched = const bool.fromEnvironment('LAUNCHED'),
    // The application id, not an address: `jaspr build` refuses a `--dart-define`
    // whose value contains `=`, and every Google Play address does.
    this.playAppId = const String.fromEnvironment('PLAY_APP_ID'),
    required super.child,
    super.key,
  });

  final bool isLaunched;

  /// Empty while the app has no public page on Google Play.
  final String playAppId;

  static Launch of(BuildContext context) =>
      context.dependOnInheritedComponentOfExactType<Launch>() ?? const Launch(child: Component.empty());

  @override
  bool updateShouldNotify(Launch oldComponent) =>
      isLaunched != oldComponent.isLaunched || playAppId != oldComponent.playAppId;
}
