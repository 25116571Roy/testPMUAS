import 'package:flutter/foundation.dart';

/// Structured debug-only logger following MP-PM-05 & MP-PM-06 safe logging rules.
/// Never prints sensitive credentials or personal data; emits logs only in debug mode.
class AppLogger {
  AppLogger._();

  static void debug(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[DEBUG][$tag] $message');
    }
  }

  static void info(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[INFO][$tag] $message');
    }
  }

  static void warning(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[WARN][$tag] $message');
    }
  }

  static void error(String tag, String message) {
    if (kDebugMode) {
      debugPrint('[ERROR][$tag] $message');
    }
  }
}
