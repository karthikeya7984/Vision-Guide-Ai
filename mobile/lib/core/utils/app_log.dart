import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Small logging facade. Debug data stays in the debug log; release builds
/// log only warnings and errors.
class AppLog {
  const AppLog._();

  static void debug(String message, {String name = 'visionguide'}) {
    if (kDebugMode) {
      developer.log(message, name: name);
    }
  }

  static void warn(String message, {Object? error, String name = 'visionguide'}) {
    developer.log(message, name: name, error: error, level: 900);
  }

  static void error(String message, {Object? error, StackTrace? stack, String name = 'visionguide'}) {
    developer.log(message, name: name, error: error, stackTrace: stack, level: 1000);
  }
}
