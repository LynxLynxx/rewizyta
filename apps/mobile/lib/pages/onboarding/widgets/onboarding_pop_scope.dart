import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// System back on the second step returns to the first, not out of the screen.
class const OnboardingPopScope({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final step = context.select<OnboardingCubit, OnboardingStep>((cubit) => cubit.state.step);
    return PopScope(
      canPop: step == OnboardingStep.profile,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.read<OnboardingCubit>().back();
      },
      child: child,
    );
  }
}
