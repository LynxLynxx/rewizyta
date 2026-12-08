import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/pages/sign_in/widgets/sign_in_pop_scope.dart';
import 'package:rewizyta/pages/sign_in/widgets/sign_in_step_form.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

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
    return const SignInPopScope(
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.lg,
            ),
            child: AutofillGroup(child: SignInStepForm()),
          ),
        ),
      ),
    );
  }
}
