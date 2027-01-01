import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/account/widgets/change_password_cancel_button.dart';
import 'package:rewizyta/pages/account/widgets/change_password_failure_text.dart';
import 'package:rewizyta/pages/account/widgets/change_password_fields.dart';
import 'package:rewizyta/pages/account/widgets/change_password_pop_scope.dart';
import 'package:rewizyta/pages/account/widgets/change_password_submit_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The password change: the current password and the new one.
class const ChangePasswordSheet({super.key}) extends StatelessWidget {
  static Future<void> show(BuildContext context) {
    return showAppSheet<void>(context, builder: (context) => const ChangePasswordSheet());
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<ChangePasswordCubit>(),
      child: const ChangePasswordSheetView(),
    );
  }
}

@visibleForTesting
class const ChangePasswordSheetView({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ChangePasswordPopScope(
      child: KeyboardInset(
        child: AppSheetBody(
          children: [
            Semantics(
              header: true,
              child: Text(l10n.accountChangePassword, style: context.textTheme.headlineSmall),
            ),
            const SizedBox(height: AppSpacing.md),
            // One group, so a password manager can offer to save the new password.
            // Leaving it saves nothing: the submit button does, after a change.
            const AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [ChangePasswordCurrentField(), ChangePasswordNewField()],
              ),
            ),
            const ChangePasswordFailureText(),
            const ChangePasswordSubmitButton(),
            const SizedBox(height: AppSpacing.sm),
            const ChangePasswordCancelButton(),
          ],
        ),
      ),
    );
  }
}
