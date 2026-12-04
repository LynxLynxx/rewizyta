import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/theme/app_colors.dart';
import 'package:rewizyta/app/theme/app_theme.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/widgets/labeled_field.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// Logowanie (`/sign-in`): the session gate's only screen. Sign in, create an
/// account confirmed by the mailed code, or set a new password with the
/// mailed code. Leaving it is the gate's job: a session sends the router to
/// Dziś.
class const SignInPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<SignInCubit>(),
      child: const SignInView(),
    );
  }
}

@visibleForTesting
class const SignInView({super.key}) extends StatefulWidget {
  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState()
    extends State<SignInView>
    with
        ErrorHandlerStateMixin<SignInCubit, SignInView>,
        SignalHandlerStateMixin<SignInCubit, SignInSignal, SignInView> {
  @override
  void handleSignal(SignInSignal signal) {
    switch (signal) {
      case SignInSignal.codeSent:
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.signInCodeSent)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SignInCubit>().state;
    final step = state.step;
    return PopScope(
      // Back on any other step returns to sign in, not out of the app; while
      // a call runs it does nothing.
      canPop: step == SignInStep.signIn && !state.isBusy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !state.isBusy) context.read<SignInCubit>().goTo(SignInStep.signIn);
      },
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.lg,
            ),
            child: AutofillGroup(
              // Fields rebuild with the step and start from the state, so the
              // e-mail carries over and a code never does.
              child: KeyedSubtree(
                key: ValueKey(step),
                child: _StepForm(state: state),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class const _StepForm({required final SignInState state}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    SignInCubit cubit() => context.read<SignInCubit>();
    final step = state.step;
    final isNewPassword = step == SignInStep.signUp || step == SignInStep.resetPassword;
    final (title, lead, submit) = switch (step) {
      SignInStep.signIn => (l10n.signInTitle, l10n.signInLead, l10n.signInSubmit),
      SignInStep.signUp => (l10n.signUpTitle, l10n.signUpLead, l10n.signUpSubmit),
      SignInStep.confirmSignUp => (
        l10n.confirmSignUpTitle,
        l10n.confirmSignUpLead(codeLength, state.email.trim()),
        l10n.confirmSignUpSubmit,
      ),
      SignInStep.requestReset => (
        l10n.resetPasswordTitle,
        l10n.requestResetLead,
        l10n.requestResetSubmit,
      ),
      SignInStep.resetPassword => (
        l10n.resetPasswordTitle,
        l10n.resetPasswordLead(state.email.trim()),
        l10n.resetPasswordSubmit,
      ),
    };
    final mono = context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono);
    // The keyboard's action key submits from the step's last field.
    final emailIsLast = step == SignInStep.requestReset;
    final codeIsLast = step == SignInStep.confirmSignUp;
    // Links wait while a call runs, so its result never lands on a step left.
    void Function()? unlessBusy(void Function() action) => state.isBusy ? null : action;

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
        if (step case SignInStep.signIn || SignInStep.signUp || SignInStep.requestReset)
          LabeledField(
            label: l10n.signInEmail,
            child: TextFormField(
              initialValue: state.email,
              onChanged: (value) => cubit().update(email: value),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: emailIsLast ? TextInputAction.done : TextInputAction.next,
              onFieldSubmitted: emailIsLast ? (_) => cubit().submit() : null,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(errorText: state.emailError?.localizedMessage(l10n)),
            ),
          ),
        if (step case SignInStep.confirmSignUp || SignInStep.resetPassword)
          LabeledField(
            label: l10n.signInCode,
            child: TextFormField(
              initialValue: state.code,
              onChanged: (value) => cubit().update(code: value),
              keyboardType: TextInputType.number,
              textInputAction: codeIsLast ? TextInputAction.done : TextInputAction.next,
              onFieldSubmitted: codeIsLast ? (_) => cubit().submit() : null,
              autofillHints: const [AutofillHints.oneTimeCode],
              style: mono,
              decoration: InputDecoration(errorText: state.codeError?.localizedMessage(l10n)),
            ),
          ),
        if (step != SignInStep.confirmSignUp && step != SignInStep.requestReset)
          LabeledField(
            label: step == SignInStep.resetPassword
                ? l10n.resetPasswordNewPassword
                : l10n.signInPassword,
            child: TextFormField(
              initialValue: state.password,
              onChanged: (value) => cubit().update(password: value),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              autofillHints: [
                if (isNewPassword) AutofillHints.newPassword else AutofillHints.password,
              ],
              onFieldSubmitted: (_) => cubit().submit(),
              decoration: InputDecoration(
                helperText: isNewPassword ? l10n.signInNewPasswordHelper(minPasswordLength) : null,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          onPressed: state.canSubmit ? cubit().submit : null,
          // Any call, a resent code too, shows here and is read aloud; the
          // button keeps its place, so screen-reader focus stays on it.
          child: state.isBusy
              ? Semantics(
                  liveRegion: true,
                  label: l10n.signInBusy,
                  child: const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : Text(submit),
        ),
        const SizedBox(height: AppSpacing.md),
        if (step == SignInStep.signIn) ...[
          TextButton(
            onPressed: unlessBusy(() => cubit().goTo(SignInStep.signUp)),
            child: Text(l10n.signInCreateAccount),
          ),
          TextButton(
            onPressed: unlessBusy(() => cubit().goTo(SignInStep.requestReset)),
            child: Text(l10n.signInForgotPassword),
          ),
        ],
        if (step case SignInStep.confirmSignUp || SignInStep.resetPassword)
          TextButton(
            onPressed: unlessBusy(cubit().resendCode),
            child: Text(l10n.signInResendCode),
          ),
        if (step != SignInStep.signIn)
          TextButton(
            onPressed: unlessBusy(() => cubit().goTo(SignInStep.signIn)),
            child: Text(l10n.signInBackToSignIn),
          ),
      ],
    );
  }
}
