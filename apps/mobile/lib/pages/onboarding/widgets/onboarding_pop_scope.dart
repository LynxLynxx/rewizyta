import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// System back past the first step returns to the one before, not out of the screen.
class const OnboardingPopScope({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isFirst = context.select<OnboardingCubit, bool>(
      (cubit) => cubit.state.step == cubit.state.steps.first,
    );
    return PopScope(
      canPop: isFirst,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.read<OnboardingCubit>().back();
      },
      child: child,
    );
  }
}
