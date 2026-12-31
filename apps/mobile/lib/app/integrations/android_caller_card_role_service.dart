import 'package:flutter/services.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// The call-screening role through `MainActivity` (`CallerCardRole.kt`).
final class const AndroidCallerCardRoleService() implements CallerCardRoleService {
  static const _channel = MethodChannel('org.rsapps.rewizyta/caller_card_role');

  @override
  Future<CallerCardAccess> access() => _read('access');

  @override
  Future<CallerCardAccess> request() => _read('request');

  @override
  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      // As when no app takes the intent: nothing happens.
    }
  }

  Future<CallerCardAccess> _read(String method) async {
    try {
      final name = await _channel.invokeMethod<String>(method);
      return CallerCardAccess.values.asNameMap()[name] ?? CallerCardAccess.unsupported;
    } on PlatformException {
      return CallerCardAccess.unsupported;
    }
  }
}
