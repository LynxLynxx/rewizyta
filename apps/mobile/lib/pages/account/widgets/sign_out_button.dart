import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';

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
      builder: (context) => AlertDialog(
        title: Text(l10n.accountSignOutQuestion),
        content: Text(l10n.accountUnsent(pending)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.accountSignOutAnyway),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await cubit.signOut();
  }
}
