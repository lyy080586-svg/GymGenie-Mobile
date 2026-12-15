import 'package:flutter/foundation.dart';

import 'package:gym_genie/core/utils/app_logger.dart';

/// Test sink invoked only when [logExerciseImageErrorInDebug] runs in debug mode.
typedef ExerciseImageErrorLogSink = void Function({
  required String surface,
  required String url,
  required Object error,
  required bool willRetryFallback,
});

@visibleForTesting
ExerciseImageErrorLogSink? debugExerciseImageErrorSink;

/// Logs exercise image load errors strictly in debug builds (`kDebugMode`).
void logExerciseImageErrorInDebug({
  required String surface,
  required String url,
  required Object error,
  StackTrace? stackTrace,
  bool willRetryFallback = false,
}) {
  if (!kDebugMode) return;
  debugExerciseImageErrorSink?.call(
    surface: surface,
    url: url,
    error: error,
    willRetryFallback: willRetryFallback,
  );
  AppLogger.w(
    '[$surface] Image load failed for $url (retryFallback=$willRetryFallback)',
    error: error,
    stackTrace: stackTrace,
  );
}
