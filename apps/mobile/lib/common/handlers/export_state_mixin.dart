import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/export_unsent_dialog.dart';
import 'package:rewizyta/common/share_export.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// The export of a page that provides an [AccountCubit]: shares the ZIP, asks
/// about unsent changes, says why it failed and drops the result of a screen
/// that was left or covered.
///
/// Of the cubit's errors it shows only [LocalizedAccountFailedException], so a
/// page with its own error handler for this cubit skips that type.
mixin ExportStateMixin<T extends StatefulWidget> on State<T> {
  late final StreamSubscription<Object> _exportErrors;
  late final StreamSubscription<AccountExportHasUnsent> _unsentSignals;

  /// Whose data the last started export holds; null for the whole account.
  String? _clientId;

  /// The screen was left since the last export started, so that export is
  /// dropped, also when the technician is back before it ends.
  bool _wasLeft = false;

  /// What a finished export waits on while the app is not resumed.
  Completer<void>? _resumed;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<AccountCubit>();
    _exportErrors = cubit.errorStream.listen(_showExportError);
    _unsentSignals = cubit.signalStream.listen(
      (signal) => unawaited(_askAboutUnsent(signal.count)),
    );
    _lifecycle = AppLifecycleListener(onResume: _stopWaiting);
  }

  @override
  void dispose() {
    unawaited(_exportErrors.cancel());
    unawaited(_unsentSignals.cancel());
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

  /// Exports the account's data, or [clientId]'s only.
  Future<void> startExport({String? clientId}) {
    _clientId = clientId;
    return _export();
  }

  Future<void> _export({bool ignoreUnsent = false}) {
    // Also here, not only in shareExport: an export that fails to fetch must not
    // leave the file of the one before.
    unawaited(clearExports());
    _wasLeft = false;
    return context.read<AccountCubit>().exportData(
      clientId: _clientId,
      ignoreUnsent: ignoreUnsent,
      share: _shareWhenResumed,
    );
  }

  void _showExportError(Object error) {
    if (error is! LocalizedAccountFailedException || _isExportDropped) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message(context))));
  }

  Future<void> _askAboutUnsent(int count) async {
    if (_isExportDropped) return;
    if (await confirmExportWithoutUnsent(context, count) && mounted) {
      await _export(ignoreUnsent: true);
    }
  }

  /// In the background Android may block the share sheet, and the technician
  /// would get nothing, so the ZIP waits for the return to the app.
  Future<void> _shareWhenResumed(Uint8List zip) async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) {
      await (_resumed = Completer<void>()).future;
    }
    // shareExport clears the folder first, which would take the ZIP that
    // another screen's export has just shared.
    if (_isExportDropped) return;
    await shareExport(zip, isClient: _clientId != null, isDropped: () => _isExportDropped);
  }

  /// The route is also asked directly: a result can arrive after a pop or a
  /// push and before the frame that reports it.
  bool get _isExportDropped =>
      !mounted || _wasLeft || !(ModalRoute.of(context)?.isCurrent ?? false);
}
