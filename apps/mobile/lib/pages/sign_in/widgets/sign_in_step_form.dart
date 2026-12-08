import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/sign_in/widgets/sign_in_fields.dart';
import 'package:rewizyta/pages/sign_in/widgets/sign_in_links.dart';
import 'package:rewizyta/pages/sign_in/widgets/sign_in_submit_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The title, lead, fields and links of the current step.
class const SignInStepForm({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final (step, email) = context.select<SignInCubit, (SignInStep, String)>((cubit) {
      final SignInState(:step, :email) = cubit.state;
      // Only the code steps' leads name the e-mail. Selecting it elsewhere
      // would rebuild the form on every keystroke in the e-mail field.
      final isNamed = step == SignInStep.confirmSignUp || step == SignInStep.resetPassword;
      return (step, isNamed ? email.trim() : '');
    });
    // Fields rebuild with the step and start from the state, so the e-mail
    // carries over and a code never does.
    return _StepForm(key: ValueKey(step), step: step, email: email);
  }
}

class const _StepForm({super.key, required final SignInStep step, required final String email})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (title, lead, submit) = switch (step) {
      SignInStep.signIn => (l10n.signInTitle, l10n.signInLead, l10n.signInSubmit),
      SignInStep.signUp => (l10n.signUpTitle, l10n.signUpLead, l10n.signUpSubmit),
      SignInStep.confirmSignUp => (
        l10n.confirmSignUpTitle,
        l10n.confirmSignUpLead(codeLength, email),
        l10n.confirmSignUpSubmit,
      ),
      SignInStep.requestReset => (
        l10n.resetPasswordTitle,
        l10n.requestResetLead,
        l10n.requestResetSubmit,
      ),
      SignInStep.resetPassword => (
        l10n.resetPasswordTitle,
        l10n.resetPasswordLead(email),
        l10n.resetPasswordSubmit,
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.appTitle, style: context.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.lg),
        // A heading, announced when a call moves the form to another step.
        Semantics(
          header: true,
          // Android marks a heading by its level alone.
          headingLevel: 1,
          liveRegion: true,
          child: Text(title, style: context.textTheme.headlineSmall),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(lead),
        const SizedBox(height: AppSpacing.lg),
        // The keyboard's action key submits from the step's last field.
        if (step case SignInStep.signIn || SignInStep.signUp || SignInStep.requestReset)
          SignInEmailField(isLast: step == SignInStep.requestReset),
        if (step case SignInStep.confirmSignUp || SignInStep.resetPassword)
          SignInCodeField(isLast: step == SignInStep.confirmSignUp),
        if (step != SignInStep.confirmSignUp && step != SignInStep.requestReset)
          SignInPasswordField(
            label: step == SignInStep.resetPassword
                ? l10n.resetPasswordNewPassword
                : l10n.signInPassword,
            isNewPassword: step == SignInStep.signUp || step == SignInStep.resetPassword,
          ),
        const SizedBox(height: AppSpacing.sm),
        SignInSubmitButton(label: submit),
        const SizedBox(height: AppSpacing.md),
        SignInLinks(step: step),
      ],
    );
  }
}
