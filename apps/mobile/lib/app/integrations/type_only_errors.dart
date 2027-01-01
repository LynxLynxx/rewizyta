import 'package:flutter/foundation.dart';

/// The error handlers of an engine without reporting. The default printers would
/// log an error's text, which can quote data; these print [failure] and the type.
void printErrorTypesOnly(String failure) {
  PlatformDispatcher.instance.onError = (error, _) {
    debugPrint('$failure: ${error.runtimeType}');
    return true;
  };
  FlutterError.onError = (details) {
    debugPrint('$failure: ${details.exception.runtimeType}');
  };
}
