// Logowanie's fields. Each reads its value once, as a TextFormField does;
// SignInStepForm's step key is what resets them.

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

class const SignInEmailField({super.key, required final bool isLast}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final error = context.select<SignInCubit, SignInFieldError?>(
      (cubit) => cubit.state.emailError,
    );
    final l10n = context.l10n;
    return LabeledField(
      label: l10n.signInEmail,
      child: TextFormField(
        // Read once: selecting it would rebuild per keystroke.
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<SignInCubit>().state.email,
        onChanged: (value) => context.read<SignInCubit>().update(email: value),
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: isLast ? (_) => context.read<SignInCubit>().submit() : null,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(errorText: error?.localizedMessage(l10n)),
      ),
    );
  }
}

class const SignInCodeField({super.key, required final bool isLast}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final error = context.select<SignInCubit, SignInFieldError?>(
      (cubit) => cubit.state.codeError,
    );
    final l10n = context.l10n;
    return LabeledField(
      label: l10n.signInCode,
      child: TextFormField(
        // Read once: selecting it would rebuild per keystroke.
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<SignInCubit>().state.code,
        onChanged: (value) => context.read<SignInCubit>().update(code: value),
        keyboardType: TextInputType.number,
        textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
        onFieldSubmitted: isLast ? (_) => context.read<SignInCubit>().submit() : null,
        autofillHints: const [AutofillHints.oneTimeCode],
        style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono),
        decoration: InputDecoration(errorText: error?.localizedMessage(l10n)),
      ),
    );
  }
}

class const SignInPasswordField({
  super.key,
  required final String label,
  required final bool isNewPassword,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LabeledField(
      label: label,
      child: TextFormField(
        // Read once: selecting it would rebuild per keystroke.
        // ignore: leancode_lint/avoid_context_read_in_build
        initialValue: context.read<SignInCubit>().state.password,
        onChanged: (value) => context.read<SignInCubit>().update(password: value),
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        autofillHints: [
          if (isNewPassword) AutofillHints.newPassword else AutofillHints.password,
        ],
        onFieldSubmitted: (_) => context.read<SignInCubit>().submit(),
        decoration: InputDecoration(
          helperText: isNewPassword
              ? context.l10n.signInNewPasswordHelper(minPasswordLength)
              : null,
        ),
      ),
    );
  }
}
