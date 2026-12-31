import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_cancel_button.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_export_hint.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_failure_text.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_fields.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_intro.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_pop_scope.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_submit_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The account deletion: what goes, the way to export first, the password and
/// the word to type. The router's gate removes it once the account is gone.
class const DeleteAccountSheet({super.key}) extends StatelessWidget {
  /// Completes with true when the technician wants to export first. The caller
  /// does it: a screen under a sheet drops its export.
  static Future<bool?> show(BuildContext context) {
    return showAppSheet<bool>(context, builder: (context) => const DeleteAccountSheet());
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<DeleteAccountCubit>(),
      child: const DeleteAccountSheetView(),
    );
  }
}

@visibleForTesting
class const DeleteAccountSheetView({super.key}) extends StatefulWidget {
  @override
  State<DeleteAccountSheetView> createState() => _DeleteAccountSheetViewState();
}

class _DeleteAccountSheetViewState() extends State<DeleteAccountSheetView> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.read<DeleteAccountCubit>().init(word: context.l10n.accountDeleteWord);
  }

  @override
  Widget build(BuildContext context) {
    return const DeleteAccountPopScope(
      child: KeyboardInset(
        child: AppSheetBody(
          children: [
            DeleteAccountIntro(),
            SizedBox(height: AppSpacing.md),
            DeleteAccountExportHint(),
            SizedBox(height: AppSpacing.md),
            DeleteAccountPasswordField(),
            DeleteAccountWordField(),
            DeleteAccountFailureText(),
            DeleteAccountSubmitButton(),
            SizedBox(height: AppSpacing.sm),
            DeleteAccountCancelButton(),
          ],
        ),
      ),
    );
  }
}
