import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/account/widgets/change_password_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Which e-mail the account uses, and the way to change its password. Takes no
/// room without a session.
class const AccountEmailCard({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final email = context.select<AccountCubit, String?>((cubit) => cubit.state.email);
    if (email == null) return const SizedBox.shrink();
    return _AccountEmailCard(email: email);
  }
}

class const _AccountEmailCard({required final String email}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final muted = context.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xs,
            children: [
              Text(l10n.signInEmail, style: context.textTheme.labelMedium?.copyWith(color: muted)),
              Text(email, style: context.textTheme.bodyLarge?.copyWith(fontFamily: AppFonts.mono)),
              Text(
                l10n.accountEmailHint,
                style: context.textTheme.bodySmall?.copyWith(color: muted),
              ),
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.sm),
                child: ChangePasswordButton(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
