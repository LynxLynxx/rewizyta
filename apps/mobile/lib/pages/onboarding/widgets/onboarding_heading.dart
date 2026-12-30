import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The question a step asks, as the screen's heading.
class const OnboardingHeading({super.key, required final String text}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      // Android marks a heading by its level alone.
      headingLevel: 1,
      child: Text(text, style: context.textTheme.headlineMedium),
    );
  }
}
