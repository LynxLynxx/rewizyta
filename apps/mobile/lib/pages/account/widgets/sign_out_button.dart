import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// "Wyloguj się". With changes still unsent it asks first: they stay on the
/// phone and go out after the next sign-in, but until then they are not on
/// the server.
class const SignOutButton({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final pending = context.select<AccountCubit, int>((cubit) => cubit.state.pendingCount);
    return OutlinedButton(
      onPressed: () => unawaited(_signOut(context, pending)),
      child: Text(context.l10n.accountSignOut),
    );
  }

  static Future<void> _signOut(BuildContext context, int pending) async {
    final cubit = context.read<AccountCubit>();
    if (pending == 0) {
      await cubit.signOut();
      return;
    }
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: l10n.accountSignOutQuestion,
        message: l10n.accountUnsent(pending),
        action: l10n.accountSignOutAnyway,
        cancel: l10n.cancel,
      ),
    );
    if (confirmed ?? false) await cubit.signOut();
  }
}
