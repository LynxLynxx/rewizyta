import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with [zip] as `rewizyta-YYYY-MM-DD.zip`, or
/// `rewizyta-klient-YYYY-MM-DD.zip` for one client's data ([isClient]), dated by
/// the phone, and returns when the sheet does. Closing it is not an error.
///
/// Nothing is shared once [isDropped] says so, also when it turns true while
/// the file is written. A shared file stays until the next [clearExports]: the
/// other app may still be reading it.
Future<void> shareExport(Uint8List zip, {bool isClient = false, bool Function()? isDropped}) async {
  await clearExports();
  if (isDropped?.call() ?? false) return;
  final temporary = await getTemporaryDirectory();
  final folder = await Directory('${temporary.path}/export').create(recursive: true);
  final today = DateTime.now().toIso8601String().substring(0, 10);
  final name = isClient ? 'rewizyta-klient' : 'rewizyta';
  final file = File('${folder.path}/$name-$today.zip');
  await file.writeAsBytes(zip, flush: true);
  if (isDropped?.call() ?? false) {
    await clearExports();
    return;
  }
  await SharePlus.instance.share(
    ShareParams(files: [XFile(file.path, mimeType: 'application/zip')]),
  );
}

/// Deletes every export left on the phone: ours, and the copy `share_plus`
/// keeps on Android. Runs before an export, at app start and when a session
/// ends. A failed clean-up stops none of them, so this does not throw unless
/// [rethrowFailure] asks for the first failure, after both folders were tried.
/// A folder that is not there is not a failure.
Future<void> clearExports({bool rethrowFailure = false}) async {
  (Exception, StackTrace)? failure;
  for (final name in const ['export', 'share_plus']) {
    try {
      final temporary = await getTemporaryDirectory();
      await Directory('${temporary.path}/$name').delete(recursive: true);
    } on PathNotFoundException {
      // Nothing there.
    } on Exception catch (error, st) {
      // It cannot be deleted now: the next run tries again.
      failure ??= (error, st);
    }
  }
  if (failure case (final error, final st)? when rethrowFailure) {
    Error.throwWithStackTrace(error, st);
  }
}
