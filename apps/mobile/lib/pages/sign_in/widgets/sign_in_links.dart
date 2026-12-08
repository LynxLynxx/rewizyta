import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

/// The step's links to the other steps, and "send the code again".
class const SignInLinks({super.key, required final SignInStep step}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isBusy = context.select<SignInCubit, bool>((cubit) => cubit.state.isBusy);
    return _Links(
      step: step,
      isBusy: isBusy,
      onGoTo: (step) => context.read<SignInCubit>().goTo(step),
      onResendCode: () => context.read<SignInCubit>().resendCode(),
    );
  }
}

class const _Links({
  required final SignInStep step,
  required final bool isBusy,
  required final ValueChanged<SignInStep> onGoTo,
  required final VoidCallback onResendCode,
}) extends StatelessWidget {
  // Links wait while a call runs, so its result never lands on a step left.
  VoidCallback? _unlessBusy(VoidCallback action) => isBusy ? null : action;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (step == SignInStep.signIn) ...[
          TextButton(
            onPressed: _unlessBusy(() => onGoTo(SignInStep.signUp)),
            child: Text(l10n.signInCreateAccount),
          ),
          TextButton(
            onPressed: _unlessBusy(() => onGoTo(SignInStep.requestReset)),
            child: Text(l10n.signInForgotPassword),
          ),
        ],
        if (step case SignInStep.confirmSignUp || SignInStep.resetPassword)
          TextButton(onPressed: _unlessBusy(onResendCode), child: Text(l10n.signInResendCode)),
        if (step != SignInStep.signIn)
          TextButton(
            onPressed: _unlessBusy(() => onGoTo(SignInStep.signIn)),
            child: Text(l10n.signInBackToSignIn),
          ),
      ],
    );
  }
}
