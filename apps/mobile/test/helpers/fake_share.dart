import 'dart:io';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

/// Records what was handed to the share sheet; [error] makes it fail to open.
/// `SharePlus.instance` keeps the platform it first saw, so a test file installs
/// one (`SharePlatform.instance = share`) and [reset]s it between tests.
class FakeShare() extends SharePlatform with MockPlatformInterfaceMixin {
  final List<ShareParams> shared = [];
  final List<List<int>> contents = [];
  Exception? error;
  ShareResult result = const ShareResult('', ShareResultStatus.dismissed);

  void reset() {
    shared.clear();
    contents.clear();
    error = null;
  }

  @override
  Future<ShareResult> share(ShareParams params) async {
    if (error case final error?) throw error;
    shared.add(params);
    contents.add(File(params.files!.single.path).readAsBytesSync());
    return result;
  }
}
