/// GymGenie — Professional Logging System
///
/// Provides a centralized, environment-aware logging facade.
/// - **Debug mode**: Verbose, colorful output with method names.
/// - **Release mode**: Minimal output (warnings and errors only).
///
/// Usage:
/// ```dart
/// AppLogger.d('Loaded 20 exercises');       // debug
/// AppLogger.i('User signed in');            // info
/// AppLogger.w('Cache expired, refetching'); // warning
/// AppLogger.e('Failed to load', error: e);  // error
/// ```
library;

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

/// Singleton-style logging utility.
///
/// Wraps the `logger` package and automatically configures output
/// based on [kDebugMode] vs release.
abstract final class AppLogger {
  static final Logger _logger = Logger(
    printer: PrettyPrinter(
      methodCount: kDebugMode ? 2 : 0,
      errorMethodCount: 5,
      lineLength: 80,
      colors: true,
      printEmojis: true,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
    level: kDebugMode ? Level.debug : Level.warning,
    filter: kDebugMode ? DevelopmentFilter() : ProductionFilter(),
  );

  /// Log a debug message (dev only).
  static void d(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.d(message, error: error, stackTrace: stackTrace);
  }

  /// Log an info message.
  static void i(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.i(message, error: error, stackTrace: stackTrace);
  }

  /// Log a warning message.
  static void w(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.w(message, error: error, stackTrace: stackTrace);
  }

  /// Log an error message.
  static void e(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.e(message, error: error, stackTrace: stackTrace);
  }

  /// Log a fatal / WTF message.
  static void f(String message, {dynamic error, StackTrace? stackTrace}) {
    _logger.f(message, error: error, stackTrace: stackTrace);
  }
}
