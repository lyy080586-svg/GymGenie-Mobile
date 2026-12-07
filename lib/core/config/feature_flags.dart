/// GymGenie — Feature Flags
///
/// Runtime-toggleable feature flags backed by environment variables.
/// In a production app, these could be backed by a remote config service
/// (e.g., Firebase Remote Config, LaunchDarkly). For the MVP, we read
/// from `.env` via [EnvConfig].
library;

import 'package:gym_genie/core/config/env_config.dart';

/// Provides runtime feature flag checks.
///
/// Usage:
/// ```dart
/// Feature flags for optional, non-role-gated capabilities.
/// ```
abstract final class FeatureFlags {
  /// Whether the global search bar is enabled.
  static bool get isSearchEnabled => EnvConfig.enableSearch;

  /// Whether the YouTube video player is shown on the detail screen.
  static bool get isVideoPlayerEnabled => EnvConfig.enableVideoPlayer;

  /// Whether analytics events are collected.
  static bool get isAnalyticsEnabled => EnvConfig.enableAnalytics;

  /// Whether crash reports are sent to a monitoring service.
  static bool get isCrashReportingEnabled => EnvConfig.enableCrashReporting;
}
