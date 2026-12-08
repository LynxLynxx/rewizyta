import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

/// Back on any step but sign in returns to it, not out of the app; while a
/// call runs it does nothing.
class const SignInPopScope({super.key, required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, isBusy) = context.select<SignInCubit, (SignInStep, bool)>(
      (cubit) => (cubit.state.step, cubit.state.isBusy),
    );
    return PopScope(
      canPop: step == SignInStep.signIn && !isBusy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isBusy) context.read<SignInCubit>().goTo(SignInStep.signIn);
      },
      child: child,
    );
  }
}
