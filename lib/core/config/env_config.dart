/// GymGenie — Environment Configuration
///
/// Centralizes access to all environment variables loaded from `.env`.
/// Uses [flutter_dotenv] for loading and provides typed accessors
/// with compile-time safety for required values.
library;

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Provides typed, centralized access to environment variables.
///
/// All env values are accessed through this class — never directly via
/// `dotenv.env[...]` elsewhere in the codebase. This makes it trivial
/// to swap sources (e.g., for testing) and ensures a single point of failure
/// if a required variable is missing.
abstract final class EnvConfig {
  // ── Supabase ──────────────────────────────────────────────────────────

  /// The Supabase project URL (e.g., `https://xxx.supabase.co`).
  static String get supabaseUrl =>
      dotenv.env['SUPABASE_URL'] ?? _missing('SUPABASE_URL');

  /// The Supabase anonymous (public) API key.
  static String get supabaseAnonKey =>
      dotenv.env['SUPABASE_ANON_KEY'] ?? _missing('SUPABASE_ANON_KEY');

  // ── Feature Flags ─────────────────────────────────────────────────────

  /// Whether analytics tracking is enabled.
  static bool get enableAnalytics =>
      _parseBool('ENABLE_ANALYTICS', defaultValue: false);

  /// Whether crash reporting (e.g., Sentry) is enabled.
  static bool get enableCrashReporting =>
      _parseBool('ENABLE_CRASH_REPORTING', defaultValue: false);

  /// Whether the search feature is enabled.
  static bool get enableSearch =>
      _parseBool('ENABLE_SEARCH', defaultValue: true);

  /// Whether the embedded YouTube video player is enabled.
  static bool get enableVideoPlayer =>
      _parseBool('ENABLE_VIDEO_PLAYER', defaultValue: true);

  // ── AI Backend (Hugging Face Space) ───────────────────────────────

  /// URL of the deployed GymGenie AI Backend (e.g., `https://user-space.hf.space/v1/parse`).
  static String get foodParserUrl =>
      dotenv.env['HUGGING_FACE_FOOD_PARSER_URL'] ??
      _missing('HUGGING_FACE_FOOD_PARSER_URL');

  /// API key sent as `x-api-key` header for backend authentication.
  /// Returns `null` if not set (backend will allow unauthenticated access).
  static String? get foodParserApiKey => dotenv.env['API_KEY'];

  // ── Helpers ───────────────────────────────────────────────────────────

  static bool _parseBool(String key, {required bool defaultValue}) {
    final raw = dotenv.env[key];
    if (raw == null) return defaultValue;
    return raw.toLowerCase() == 'true';
  }

  static Never _missing(String key) {
    throw StateError(
      'Missing required environment variable: $key. '
      'Please check your .env file.',
    );
  }
}
