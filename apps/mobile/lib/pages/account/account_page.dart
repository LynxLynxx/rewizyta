import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/common/handlers/error_handler_state_mixin.dart';
import 'package:rewizyta/common/handlers/signal_handler_state_mixin.dart';
import 'package:rewizyta/common/share_export.dart';
import 'package:rewizyta/pages/account/widgets/analytics_switch.dart';
import 'package:rewizyta/pages/account/widgets/export_button.dart';
import 'package:rewizyta/pages/account/widgets/export_unsent_dialog.dart';
import 'package:rewizyta/pages/account/widgets/sign_out_button.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// Account screen: what signing out keeps and the way to do it, the analytics
/// switch and the export of the account's data.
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
    with
        ErrorHandlerStateMixin<AccountCubit, AccountView>,
        SignalHandlerStateMixin<AccountCubit, AccountExportHasUnsent, AccountView> {
  /// Shows unknown errors too: a failed database write is one, and a switch
  /// that does not move says nothing by itself.
  @override
  void handleError(Object error) {
    if (error is LocalizedException) handleLocalizedException(error);
  }

  @override
  void handleSignal(AccountExportHasUnsent signal) => unawaited(_askAboutUnsent(signal.count));

  Future<void> _askAboutUnsent(int count) async {
    // The signal comes after an await: no dialog over a screen that was left.
    if (!_isOnScreen) return;
    if (await confirmExportWithoutUnsent(context, count) && mounted) {
      await _export(ignoreUnsent: true);
    }
  }

  Future<void> _export({bool ignoreUnsent = false}) {
    // Also here, not only in shareExport: an export that fails to fetch must not
    // leave the file of the one before.
    unawaited(clearExports());
    return context.read<AccountCubit>().exportData(
      ignoreUnsent: ignoreUnsent,
      share: (zip) => shareExport(zip, isDropped: () => !_isOnScreen),
    );
  }

  /// False once popped, covered by another page, or behind another tab (the
  /// cubit stays open there, and tickers are off).
  bool get _isOnScreen =>
      mounted &&
      TickerMode.getValuesNotifier(context).value.enabled &&
      (ModalRoute.of(context)?.isCurrent ?? false);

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
          const AnalyticsSwitch(),
          ExportButton(onPressed: () => unawaited(_export())),
          const SizedBox(height: AppSpacing.lg),
          const SignOutButton(),
        ],
      ),
    );
  }
}
