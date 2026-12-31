import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/export_button.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/export_state_mixin.dart';
import 'package:rewizyta/pages/account/widgets/account_email_card.dart';
import 'package:rewizyta/pages/account/widgets/analytics_switch.dart';
import 'package:rewizyta/pages/account/widgets/delete_account_button.dart';
import 'package:rewizyta/pages/account/widgets/sign_out_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Account screen: the account's e-mail with the password change, the analytics
/// switch, the export of the account's data, signing out with what it keeps and
/// the account's deletion.
class const AccountPage({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => Dependencies.instance.get<AccountCubit>()..init(),
      child: const AccountView(),
    );
  }
}

@visibleForTesting
class const AccountView({super.key}) extends StatefulWidget {
  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState()
    extends State<AccountView>
    with ErrorHandlerStateMixin<AccountCubit, AccountView>, ExportStateMixin<AccountView> {
  /// Shows unknown errors too: a failed database write is one, and a switch
  /// that does not move says nothing by itself. A failed export is
  /// [ExportStateMixin]'s to show.
  @override
  void handleError(Object error) {
    if (error is LocalizedAccountFailedException) return;
    if (error is LocalizedException) handleLocalizedException(error);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: const BackAppBar(),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.moreAccount, style: context.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.accountLead,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const AccountEmailCard(),
          const AnalyticsSwitch(),
          ExportButton(
            label: l10n.accountExport,
            lead: l10n.accountExportLead,
            onPressed: () => unawaited(startExport()),
          ),
          const SizedBox(height: AppSpacing.lg),
          const SignOutButton(),
          const SizedBox(height: AppSpacing.sm),
          DeleteAccountButton(
            onExport: () {
              if (mounted) unawaited(startExport());
            },
          ),
        ],
      ),
    );
  }
}
