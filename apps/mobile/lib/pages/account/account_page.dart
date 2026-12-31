import 'dart:async';
import 'dart:typed_data';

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
  /// The screen was left since the last export started, so that export is
  /// dropped, also when the technician is back before it ends.
  bool _wasLeft = false;

  /// What a finished export waits on while the app is not resumed.
  Completer<void>? _resumed;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _stopWaiting);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    // The waiting export finds the screen gone and drops its result.
    _stopWaiting();
    super.dispose();
  }

  void _stopWaiting() {
    _resumed?.complete();
    _resumed = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another tab (the cubit stays open there, tickers are off) or another page
    // on top. Both reads subscribe, so every change lands here.
    final isShown = TickerMode.valuesOf(context).enabled;
    if (!isShown || !(ModalRoute.isCurrentOf(context) ?? false)) _wasLeft = true;
  }

  /// Shows unknown errors too: a failed database write is one, and a switch
  /// that does not move says nothing by itself.
  @override
  void handleError(Object error) {
    if (error is LocalizedAccountFailedException && _isExportDropped) return;
    if (error is LocalizedException) handleLocalizedException(error);
  }

  @override
  void handleSignal(AccountExportHasUnsent signal) => unawaited(_askAboutUnsent(signal.count));

  Future<void> _askAboutUnsent(int count) async {
    if (_isExportDropped) return;
    if (await confirmExportWithoutUnsent(context, count) && mounted) {
      await _export(ignoreUnsent: true);
    }
  }

  Future<void> _export({bool ignoreUnsent = false}) {
    // Also here, not only in shareExport: an export that fails to fetch must not
    // leave the file of the one before.
    unawaited(clearExports());
    _wasLeft = false;
    return context.read<AccountCubit>().exportData(
      ignoreUnsent: ignoreUnsent,
      share: _shareWhenResumed,
    );
  }

  /// In the background Android may block the share sheet, and the technician
  /// would get nothing, so the ZIP waits for the return to the app.
  Future<void> _shareWhenResumed(Uint8List zip) async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) {
      await (_resumed = Completer<void>()).future;
    }
    await shareExport(zip, isDropped: () => _isExportDropped);
  }

  /// The route is also asked directly: a result can arrive after a pop or a
  /// push and before the frame that reports it.
  bool get _isExportDropped =>
      !mounted || _wasLeft || !(ModalRoute.of(context)?.isCurrent ?? false);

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
