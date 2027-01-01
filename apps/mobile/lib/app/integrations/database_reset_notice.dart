import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/app/integrations/encrypted_database.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta/app/widgets/database_reset_dialog.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// Tells, once, that the local database was started anew ([databaseResetKey]),
/// at app start or on a return to the app. Only for the app's own engine: a
/// background one leaves the mark for it.
final class DatabaseResetNotice({
  required final GoRouter router,
  required final ReportingService reporting,

  /// Without a server there is nothing to load again: the error is reported and
  /// nothing is shown.
  required final bool hasServer,
  final FlutterSecureStorage storage = deviceStorage,
}) {
  AppLifecycleListener? _lifecycle;
  bool _isChecking = false;
  bool _isReported = false;

  /// The technician has read it and only the mark is left to remove.
  bool _isRead = false;

  Future<void> start() async {
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_check()));
    // The navigator is there after the first frame.
    await WidgetsBinding.instance.endOfFrame;
    await _check();
  }

  void dispose() => _lifecycle?.dispose();

  Future<void> _check() async {
    if (_isChecking) return;
    _isChecking = true;
    try {
      if (await storage.read(key: databaseResetKey) == null) return;
      if (!_isReported) {
        _isReported = true;
        unawaited(reporting.recordError(const DatabaseResetException(), StackTrace.current));
      }
      if (hasServer && !_isRead && !await _show()) return;
      // Before the delete: a failed one is retried without the dialog.
      _isRead = true;
      await storage.delete(key: databaseResetKey);
    } on Exception catch (error) {
      // The mark stays for the next return to the app.
      debugPrint('Database reset notice failed: ${error.runtimeType}');
    } finally {
      _isChecking = false;
    }
  }

  /// True once the technician has closed the dialog with its button.
  Future<bool> _show() async {
    while (true) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return false;
      final isRead = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => const DatabaseResetDialog(),
      );
      if (isRead ?? false) return true;
      // A redirect replaced the page under the dialog, and took the dialog too.
      await WidgetsBinding.instance.endOfFrame;
    }
  }
}
